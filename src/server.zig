//! Loopback HTTP server: embedded web UI + JSON API + file download.
//! Thread-per-connection (cap 16), one request per connection
//! (Connection: close + Content-Length always).

const std = @import("std");
const builtin = @import("builtin");
const smb = @import("smb.zig");
const discover = @import("discover.zig");
const web = @import("web_assets.zig");

const max_connection_threads: u32 = 16;
const idle_timeout_ms: i32 = 60 * 1000;
const header_timeout_ms = 10 * 1000;
const body_timeout_ms = 10 * 1000;
const max_json_body_bytes: usize = 32 * 1024;
const max_upload_bytes: u64 = 536870912; // 512 MiB
const session_ttl_ms: i64 = 12 * 60 * 60 * 1000;
const max_sessions: usize = 64;
const download_chunk_bytes: usize = 1024 * 1024;
const job_ttl_ms: i64 = 60 * 60 * 1000;
const max_jobs_retained_total: usize = 256;
const max_jobs_retained_session: usize = 32;
const max_jobs_active_total: usize = 16;
const max_jobs_active_session: usize = 4;
const job_worker_count: usize = 4;

const ConnectionSlots = struct {
    active: std.atomic.Value(u32) = .init(0),
    max: u32,

    fn init(max: u32) ConnectionSlots {
        return .{ .max = max };
    }

    fn tryAcquire(self: *ConnectionSlots) bool {
        const prev = self.active.fetchAdd(1, .acq_rel);
        if (prev >= self.max) {
            _ = self.active.fetchSub(1, .acq_rel);
            return false;
        }
        return true;
    }

    fn release(self: *ConnectionSlots) void {
        const prev = self.active.fetchSub(1, .acq_rel);
        std.debug.assert(prev > 0);
    }
};

const Creds = struct {
    server: []u8,
    domain: []u8,
    user: []u8,
    password: []u8,
};

const Session = struct {
    creds: Creds,
    expires_ms: i64,
};

const SessionStore = struct {
    map: std.AutoHashMapUnmanaged([32]u8, Session) = .empty,
    mu: std.Io.Mutex = .init,

    fn freeStoredCreds(creds: *Creds) void {
        zeroize(creds.password);
        std.heap.page_allocator.free(creds.server);
        std.heap.page_allocator.free(creds.domain);
        std.heap.page_allocator.free(creds.user);
        std.heap.page_allocator.free(creds.password);
    }

    fn freeRemoved(removed: *[max_sessions]Session, rn: usize) void {
        for (removed[0..rn]) |*s| freeStoredCreds(&s.creds);
    }

    fn purgeLocked(self: *SessionStore, now_ms: i64, removed: *[max_sessions]Session, rn: *usize) void {
        var keys: [max_sessions][32]u8 = undefined;
        var kn: usize = 0;
        var it = self.map.iterator();
        while (it.next()) |e| {
            if (e.value_ptr.expires_ms <= now_ms and kn < max_sessions) {
                keys[kn] = e.key_ptr.*;
                kn += 1;
            }
        }
        for (keys[0..kn]) |k| {
            if (self.map.fetchRemove(k)) |kv| {
                if (rn.* < max_sessions) {
                    removed[rn.*] = kv.value;
                    rn.* += 1;
                } else {
                    var s = kv.value;
                    freeStoredCreds(&s.creds);
                }
            }
        }
    }

    fn copy(self: *SessionStore, io: std.Io, token: [32]u8, allocator: std.mem.Allocator, now_ms: i64) !?Creds {
        var removed: [max_sessions]Session = undefined;
        var rn: usize = 0;
        var result: ?Creds = null;
        var oom = false;
        {
            self.mu.lockUncancelable(io);
            defer self.mu.unlock(io);
            self.purgeLocked(now_ms, &removed, &rn);
            if (self.map.get(token)) |sess| {
                if (dupCreds(allocator, sess.creds)) |c| {
                    result = c;
                } else |_| {
                    oom = true;
                }
            }
        }
        freeRemoved(&removed, rn);
        if (oom) return error.OutOfMemory;
        return result;
    }

    /// Takes ownership of `creds`; frees it when not stored.
    fn insert(self: *SessionStore, io: std.Io, token: [32]u8, creds: Creds, now_ms: i64) bool {
        var removed: [max_sessions]Session = undefined;
        var rn: usize = 0;
        var stored = false;
        {
            self.mu.lockUncancelable(io);
            defer self.mu.unlock(io);
            self.purgeLocked(now_ms, &removed, &rn);
            if (self.map.count() < max_sessions) {
                if (self.map.put(std.heap.page_allocator, token, .{
                    .creds = creds,
                    .expires_ms = now_ms + session_ttl_ms,
                })) |_| {
                    stored = true;
                } else |_| {}
            }
        }
        freeRemoved(&removed, rn);
        if (!stored) {
            var c = creds;
            freeStoredCreds(&c);
        }
        return stored;
    }

    fn remove(self: *SessionStore, io: std.Io, token: [32]u8, now_ms: i64) bool {
        var removed: [max_sessions]Session = undefined;
        var rn: usize = 0;
        var found: ?Session = null;
        {
            self.mu.lockUncancelable(io);
            defer self.mu.unlock(io);
            self.purgeLocked(now_ms, &removed, &rn);
            if (self.map.fetchRemove(token)) |kv| found = kv.value;
        }
        freeRemoved(&removed, rn);
        if (found) |s| {
            var sess = s;
            freeStoredCreds(&sess.creds);
            return true;
        }
        return false;
    }

    /// True if token is a live (non-expired) session. Lock order callers:
    /// jobs_mu -> sessions.mu (never the reverse).
    fn exists(self: *SessionStore, io: std.Io, token: [32]u8, now_ms: i64) bool {
        self.mu.lockUncancelable(io);
        defer self.mu.unlock(io);
        if (self.map.get(token)) |sess| return sess.expires_ms > now_ms;
        return false;
    }
};

var sessions: SessionStore = .{};
// Scope-striped locks serialize local trash mutations without a global bottleneck.
var trash_root_path: []const u8 = "";
var legacy_safe_shares: []const u8 = "";
var trash_locks: [32]std.Io.Mutex = @splat(.init);

fn trashLock(creds: *const Creds, share: []const u8) *std.Io.Mutex {
    var hash = std.hash.Wyhash.init(0);
    for (creds.server) |ch| hash.update(&.{std.ascii.toLower(ch)});
    for ([_][]const u8{ share, creds.domain, creds.user }) |part| {
        hash.update(&.{0});
        hash.update(part);
    }
    return &trash_locks[hash.final() % trash_locks.len];
}

const login_max_failures: u32 = 5;
const login_lockout_ms: i64 = 30_000;
const login_failure_window_ms: i64 = 60_000;
var login_mu: std.Io.Mutex = .init;
var login_budget: LoginBudget = .{};

// /api/discover cooldown: one LAN scan per window, process-global like login.
const discover_cooldown_ms: i64 = 5_000;
var discover_mu: std.Io.Mutex = .init;
var discover_next_allowed_ms: i64 = 0;

fn tryClaimDiscover(io: std.Io) bool {
    const now = nowMs(io);
    discover_mu.lockUncancelable(io);
    defer discover_mu.unlock(io);
    if (now < discover_next_allowed_ms) return false;
    discover_next_allowed_ms = now + discover_cooldown_ms;
    return true;
}

const LoginBudget = struct {
    failures: u32 = 0,
    in_flight: u32 = 0,
    window_start_ms: i64 = 0,
    blocked_until_ms: i64 = 0,

    fn claim(self: *LoginBudget, now: i64) bool {
        if (self.blocked_until_ms > now) return false;
        if (self.blocked_until_ms != 0 or (self.window_start_ms != 0 and now - self.window_start_ms > login_failure_window_ms)) {
            self.blocked_until_ms = 0;
            self.window_start_ms = 0;
            self.failures = 0;
        }
        if (self.failures + self.in_flight >= login_max_failures) return false;
        self.in_flight += 1;
        return true;
    }

    fn finish(self: *LoginBudget, now: i64, failed: bool) void {
        std.debug.assert(self.in_flight > 0);
        self.in_flight -= 1;
        if (!failed) return; // A successful login never resets past failures.
        if (self.window_start_ms == 0 or now - self.window_start_ms > login_failure_window_ms) {
            self.window_start_ms = now;
            self.failures = 0;
        }
        self.failures += 1;
        if (self.failures >= login_max_failures) self.blocked_until_ms = now + login_lockout_ms;
    }
};

fn beginLogin(io: std.Io) bool {
    login_mu.lockUncancelable(io);
    defer login_mu.unlock(io);
    return login_budget.claim(std.Io.Clock.awake.now(io).toMilliseconds());
}

fn finishLogin(io: std.Io, failed: bool) void {
    login_mu.lockUncancelable(io);
    defer login_mu.unlock(io);
    login_budget.finish(std.Io.Clock.awake.now(io).toMilliseconds(), failed);
}

test "login budget includes pending attempts and expires without forgetting failures on success" {
    var budget: LoginBudget = .{};
    for (0..login_max_failures) |_| try std.testing.expect(budget.claim(1000));
    try std.testing.expect(!budget.claim(1000));
    budget.finish(1000, true);
    budget.finish(1000, false);
    try std.testing.expect(budget.claim(1000));
    try std.testing.expect(!budget.claim(1000));
    for (0..login_max_failures - 1) |_| budget.finish(1000, true);
    try std.testing.expect(!budget.claim(1000 + login_lockout_ms - 1));
    try std.testing.expect(budget.claim(1000 + login_lockout_ms));
    budget.finish(1000 + login_lockout_ms, true);
    try std.testing.expect(budget.claim(1000 + login_lockout_ms + login_failure_window_ms + 1));
    try std.testing.expectEqual(@as(u32, 0), budget.failures);
    budget.finish(1000 + login_lockout_ms + login_failure_window_ms + 1, false);
}

const JobState = enum { queued, running, cancelling, done, @"error", cancelled };

fn jobIsTerminal(s: JobState) bool {
    return s == .done or s == .@"error" or s == .cancelled;
}

fn jobIsActive(s: JobState) bool {
    return s == .queued or s == .running or s == .cancelling;
}

const JobKind = enum { file, dir, trash_dir, restore_dir };

const Job = struct {
    id: [16]u8,
    owner: [32]u8,
    creds: Creds,
    from_share: []u8,
    from_path: []u8, // canonical (backslash)
    to_share: []u8,
    to_path: []u8, // canonical (backslash)
    kind: JobKind,
    progress: smb.Progress = .{},
    cancel: std.atomic.Value(bool) = .init(false),
    state: JobState = .queued,
    err_msg: ?[]const u8 = null,
    created_ms: i64,
    finished_ms: ?i64 = null,
};

var jobs: std.AutoHashMapUnmanaged([16]u8, *Job) = .empty;
var job_queue: std.ArrayList([16]u8) = .empty;
var jobs_mu: std.Io.Mutex = .init;
var jobs_cond: std.Io.Condition = .init;
var jobs_workers_count: usize = 0;

fn dupePage(s: []const u8) ![]u8 {
    return std.heap.page_allocator.dupe(u8, s);
}

fn freeCredsPage(creds: *Creds) void {
    zeroize(creds.password);
    std.heap.page_allocator.free(creds.server);
    std.heap.page_allocator.free(creds.domain);
    std.heap.page_allocator.free(creds.user);
    std.heap.page_allocator.free(creds.password);
}

fn clearJobCredsLocked(job: *Job) void {
    freeCredsPage(&job.creds);
    job.creds = .{ .server = &.{}, .domain = &.{}, .user = &.{}, .password = &.{} };
}

fn destroyJob(job: *Job) void {
    freeCredsPage(&job.creds);
    zeroize(job.owner[0..]);
    std.heap.page_allocator.free(job.from_share);
    std.heap.page_allocator.free(job.from_path);
    std.heap.page_allocator.free(job.to_share);
    std.heap.page_allocator.free(job.to_path);
    std.heap.page_allocator.destroy(job);
}

fn allocJob(
    id: [16]u8,
    owner: [32]u8,
    creds_src: anytype,
    from_share: []const u8,
    from_path: []const u8,
    to_share: []const u8,
    to_path: []const u8,
    kind: JobKind,
    created_ms: i64,
) !*Job {
    var creds = try dupCreds(std.heap.page_allocator, creds_src);
    errdefer freeCredsPage(&creds);
    const fs = try dupePage(from_share);
    errdefer std.heap.page_allocator.free(fs);
    const fp = try dupePage(from_path);
    errdefer std.heap.page_allocator.free(fp);
    const ts = try dupePage(to_share);
    errdefer std.heap.page_allocator.free(ts);
    const tp = try dupePage(to_path);
    errdefer std.heap.page_allocator.free(tp);
    const job = try std.heap.page_allocator.create(Job);
    errdefer std.heap.page_allocator.destroy(job);
    job.* = .{
        .id = id,
        .owner = owner,
        .creds = creds,
        .from_share = fs,
        .from_path = fp,
        .to_share = ts,
        .to_path = tp,
        .kind = kind,
        .created_ms = created_ms,
    };
    return job;
}

fn evictOldestTerminalLocked(owner_filter: ?[32]u8) bool {
    var victim: ?[16]u8 = null;
    var victim_fin: i64 = 0;
    var it = jobs.iterator();
    while (it.next()) |e| {
        const job = e.value_ptr.*;
        if (!jobIsTerminal(job.state)) continue;
        if (owner_filter) |of| {
            if (!std.mem.eql(u8, of[0..], job.owner[0..])) continue;
        }
        const fin = job.finished_ms orelse 0;
        if (victim == null or fin < victim_fin) {
            victim = e.key_ptr.*;
            victim_fin = fin;
        }
    }
    if (victim) |k| {
        if (jobs.fetchRemove(k)) |kv| {
            destroyJob(kv.value);
            return true;
        }
    }
    return false;
}

fn sweepJobsLocked(io: std.Io, now_ms: i64) void {
    var remove_keys: [max_jobs_retained_total + 32][16]u8 = undefined;
    var rn: usize = 0;
    var it = jobs.iterator();
    while (it.next()) |e| {
        const job = e.value_ptr.*;
        const owner_exists = sessions.exists(io, job.owner, now_ms);
        if (!owner_exists and jobIsActive(job.state)) {
            job.cancel.store(true, .release);
            if (job.state == .queued) {
                job.state = .cancelled;
                job.finished_ms = now_ms;
                job.err_msg = null;
                clearJobCredsLocked(job);
            } else if (job.state == .running) {
                job.state = .cancelling;
            }
        }
        if (jobIsTerminal(job.state)) {
            const fin = job.finished_ms orelse now_ms;
            const expired = now_ms - fin > job_ttl_ms;
            if ((expired or !owner_exists) and rn < remove_keys.len) {
                remove_keys[rn] = e.key_ptr.*;
                rn += 1;
            }
        }
    }
    for (remove_keys[0..rn]) |k| {
        if (jobs.fetchRemove(k)) |kv| destroyJob(kv.value);
    }

    // Retained caps: evict oldest terminal entries; active jobs are never evicted.
    while (jobs.count() > max_jobs_retained_total) {
        if (!evictOldestTerminalLocked(null)) break;
    }
    var owners: [max_jobs_retained_total + 32][32]u8 = undefined;
    var owners_n: usize = 0;
    var it2 = jobs.iterator();
    while (it2.next()) |e| {
        const owner = e.value_ptr.*.owner;
        var seen = false;
        for (owners[0..owners_n]) |o| {
            if (std.mem.eql(u8, o[0..], owner[0..])) {
                seen = true;
                break;
            }
        }
        if (!seen and owners_n < owners.len) {
            owners[owners_n] = owner;
            owners_n += 1;
        }
    }
    for (owners[0..owners_n]) |owner| {
        while (true) {
            var count: usize = 0;
            var it3 = jobs.iterator();
            while (it3.next()) |e| {
                if (std.mem.eql(u8, owner[0..], e.value_ptr.*.owner[0..])) count += 1;
            }
            if (count <= max_jobs_retained_session) break;
            if (!evictOldestTerminalLocked(owner)) break;
        }
    }
}

const JobCounts = struct {
    active_total: usize = 0,
    active_owner: usize = 0,
    retained_total: usize = 0,
    retained_owner: usize = 0,
};

fn jobCountsLocked(owner: [32]u8) JobCounts {
    var c: JobCounts = .{};
    var it = jobs.iterator();
    while (it.next()) |e| {
        const job = e.value_ptr.*;
        const same = std.mem.eql(u8, owner[0..], job.owner[0..]);
        c.retained_total += 1;
        if (same) c.retained_owner += 1;
        if (jobIsActive(job.state)) {
            c.active_total += 1;
            if (same) c.active_owner += 1;
        }
    }
    return c;
}

fn activeCapsExceededLocked(owner: [32]u8) bool {
    const c = jobCountsLocked(owner);
    return c.active_total >= max_jobs_active_total or c.active_owner >= max_jobs_active_session;
}

fn ensureRetainedRoomLocked(owner: [32]u8) bool {
    while (true) {
        const c = jobCountsLocked(owner);
        if (c.retained_total < max_jobs_retained_total and c.retained_owner < max_jobs_retained_session)
            return true;
        const evicted = if (c.retained_owner >= max_jobs_retained_session)
            evictOldestTerminalLocked(owner)
        else
            evictOldestTerminalLocked(null);
        if (!evicted) return false;
    }
}

fn ensureWorkersStartedLocked(io: std.Io) bool {
    if (jobs_workers_count > 0) return true;
    var i: usize = 0;
    while (i < job_worker_count) : (i += 1) {
        const t = std.Thread.spawn(.{}, workerMain, .{io}) catch {
            std.debug.print("jobs: failed to spawn worker\n", .{});
            continue;
        };
        t.detach();
        jobs_workers_count += 1;
    }
    return jobs_workers_count > 0;
}

fn jobErrString(err: smb.Error) []const u8 {
    return switch (err) {
        error.InvalidPath => "bad request",
        error.LogonFailed => "unauthorized",
        error.SigningRequired => "SMB signing required or signature verification failed",
        error.AccessDenied => "forbidden",
        error.NotFound => "not found",
        error.Conflict => "conflict",
        error.UnsupportedStreams => "alternate data streams cannot be safely preserved",
        error.StreamCheckFailed => "could not verify SMB data streams",
        error.UnsafeDirectoryServer => "server cannot safely identify links; see legacy share configuration",
        error.DirectoryDeleteIncomplete => "deletion may be partial; the verified archive is retained in trash",
        error.DirectoryRestoreIncomplete => "restoration may have published the destination; inspect it before retrying",
        error.CopyPublicationIncomplete => "copy publication could not be verified; inspect the destination and staging before retrying",
        error.CopyIdentityUnavailable => "server does not provide directory file identities required for safe copying",
        error.DirectoryStagingPresent => "directory contains hidden staging; inspect it on the SMB server after operations finish",
        error.TrashFileTooLarge => "file exceeds the 512 MiB recoverable trash limit",
        error.DirectoryTooLarge => "directory copy exceeds 10000 entries including directories or the name budget",
        error.DirectoryListingTooLarge => "directory listing exceeds 20000 entries or the 4 MiB name budget",
        error.InvalidRemoteName => "server returned a filename or share name that cannot be represented safely",
        error.Unavailable, error.OutOfMemory => "bad gateway",
        error.Cancelled => "bad gateway",
    };
}

fn legacyShareAllowed(config: []const u8, server: []const u8, share: []const u8) bool {
    var entries = std.mem.tokenizeScalar(u8, config, ',');
    while (entries.next()) |raw| {
        const entry = std.mem.trim(u8, raw, " \t");
        const sep = std.mem.indexOfScalar(u8, entry, '/') orelse continue;
        if (std.ascii.eqlIgnoreCase(entry[0..sep], server) and std.mem.eql(u8, entry[sep + 1 ..], share)) return true;
    }
    return false;
}

test "legacy directory compatibility is explicit for each server and share" {
    const config = "nas:445/docs, OTHER/home";
    try std.testing.expect(legacyShareAllowed(config, "NAS:445", "docs"));
    try std.testing.expect(!legacyShareAllowed(config, "nas:445", "private"));
    try std.testing.expect(!legacyShareAllowed(config, "nas", "docs"));
    try std.testing.expect(!legacyShareAllowed("nas/*", "nas", "docs"));
}

fn runTrashJob(io: std.Io, job: *Job) smb.Error!void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const lock = trashLock(&job.creds, job.from_share);
    lock.lockUncancelable(io);
    defer lock.unlock(io);
    const trusted = legacyShareAllowed(legacy_safe_shares, job.creds.server, job.from_share);
    if (job.kind == .restore_dir) return smb.restoreDirectory(alloc, io, toSmb(&job.creds), job.from_share, trash_root_path, job.from_path, &job.progress, &job.cancel, trusted);
    const deleted_at = formatIsoUtc(alloc, std.Io.Clock.real.now(io).toSeconds()) catch return error.Unavailable;
    const deleted_by = deletedByField(alloc, &job.creds) catch return error.Unavailable;
    _ = try smb.captureDirectory(alloc, io, toSmb(&job.creds), job.from_share, job.from_path, trash_root_path, job.id, .{
        .original_path = "",
        .deleted_at = deleted_at,
        .deleted_by = deleted_by,
    }, max_upload_bytes, &job.progress, &job.cancel, trusted);
}

fn workerMain(io: std.Io) void {
    while (true) {
        var job_opt: ?*Job = null;
        {
            jobs_mu.lockUncancelable(io);
            while (true) {
                if (job_queue.items.len > 0) {
                    const id = job_queue.orderedRemove(0);
                    if (jobs.get(id)) |j| {
                        if (j.state == .queued) {
                            const now = nowMs(io);
                            if (!sessions.exists(io, j.owner, now)) {
                                j.state = .cancelled;
                                j.finished_ms = now;
                                j.err_msg = null;
                                clearJobCredsLocked(j);
                                continue;
                            }
                            j.state = .running;
                            job_opt = j;
                            break;
                        }
                    }
                    continue;
                }
                jobs_cond.wait(io, &jobs_mu) catch {};
            }
            jobs_mu.unlock(io);
        }
        const j = job_opt.?;
        const nonce = j.id;
        const result = if (j.kind == .trash_dir or j.kind == .restore_dir) runTrashJob(io, j) else smb.copyJob(
            std.heap.page_allocator,
            toSmb(&j.creds),
            j.from_share,
            j.from_path,
            j.to_share,
            j.to_path,
            nonce,
            &j.progress,
            &j.cancel,
        );
        // Terminal transition under lock; do not touch *Job after unlock.
        jobs_mu.lockUncancelable(io);
        const finished = nowMs(io);
        if (result) |_| {
            j.state = .done;
            j.err_msg = null;
        } else |err| {
            if (err != error.DirectoryDeleteIncomplete and err != error.DirectoryRestoreIncomplete and err != error.CopyPublicationIncomplete and (err == error.Cancelled or j.cancel.load(.acquire) or j.state == .cancelling)) {
                j.state = .cancelled;
                j.err_msg = null;
            } else {
                j.state = .@"error";
                j.err_msg = jobErrString(err);
            }
        }
        j.finished_ms = finished;
        clearJobCredsLocked(j);
        jobs_mu.unlock(io);
    }
}

fn cancelJobsForOwnerLocked(owner: [32]u8, now_ms: i64) void {
    var it = jobs.iterator();
    while (it.next()) |e| {
        const job = e.value_ptr.*;
        if (!std.mem.eql(u8, owner[0..], job.owner[0..])) continue;
        if (!jobIsActive(job.state)) continue;
        job.cancel.store(true, .release);
        if (job.state == .queued) {
            job.state = .cancelled;
            job.finished_ms = now_ms;
            job.err_msg = null;
            clearJobCredsLocked(job);
        } else if (job.state == .running) {
            job.state = .cancelling;
        }
    }
}

const JobResp = struct {
    id: []const u8,
    state: []const u8,
    from_share: []const u8,
    from_path: []const u8,
    to_share: []const u8,
    to_path: []const u8,
    kind: []const u8,
    bytes_done: u64,
    bytes_total: ?u64,
    files_done: u64,
    files_total: ?u64,
    files_skipped: u64,
    @"error": ?[]const u8,
    created_at: []const u8,
    finished_at: ?[]const u8,
};

fn jobToResp(alloc: std.mem.Allocator, job: *const Job) !JobResp {
    const id_hex = std.fmt.bytesToHex(job.id, .lower);
    const id_copy = try alloc.dupe(u8, id_hex[0..]);
    const from_share = try alloc.dupe(u8, job.from_share);
    const to_share = try alloc.dupe(u8, job.to_share);
    const from_path = try smb.toSlashPath(alloc, job.from_path);
    const to_path = try smb.toSlashPath(alloc, job.to_path);
    const created_at = try formatIsoUtc(alloc, @divTrunc(job.created_ms, 1000));
    const finished_at: ?[]const u8 = if (job.finished_ms) |fm|
        try formatIsoUtc(alloc, @divTrunc(fm, 1000))
    else
        null;
    const bt_raw = job.progress.bytes_total.load(.monotonic);
    const ft_raw = job.progress.files_total.load(.monotonic);
    return .{
        .id = id_copy,
        .state = @tagName(job.state),
        .from_share = from_share,
        .from_path = from_path,
        .to_share = to_share,
        .to_path = to_path,
        .kind = @tagName(job.kind),
        .bytes_done = job.progress.bytes_done.load(.monotonic),
        .bytes_total = if (bt_raw < 0) null else @intCast(bt_raw),
        .files_done = job.progress.files_done.load(.monotonic),
        .files_total = if (ft_raw < 0) null else @intCast(ft_raw),
        .files_skipped = job.progress.files_skipped.load(.monotonic),
        .@"error" = job.err_msg,
        .created_at = created_at,
        .finished_at = finished_at,
    };
}

fn zeroize(s: []u8) void {
    for (s) |*b| {
        const vp: *volatile u8 = @volatileCast(b);
        vp.* = 0;
    }
}

fn dupCreds(allocator: std.mem.Allocator, src: anytype) !Creds {
    const server = try allocator.dupe(u8, src.server);
    errdefer allocator.free(server);
    const domain = try allocator.dupe(u8, src.domain);
    errdefer allocator.free(domain);
    const user = try allocator.dupe(u8, src.user);
    errdefer allocator.free(user);
    const password = try allocator.dupe(u8, src.password);
    return .{ .server = server, .domain = domain, .user = user, .password = password };
}

fn toSmb(c: *const Creds) smb.Creds {
    return .{ .server = c.server, .domain = c.domain, .user = c.user, .password = c.password };
}

fn nowMs(io: std.Io) i64 {
    return std.Io.Clock.real.now(io).toMilliseconds();
}

pub fn serve(io: std.Io, port: u16, trash_root: []const u8, legacy_shares: []const u8) !void {
    trash_root_path = trash_root;
    legacy_safe_shares = legacy_shares;
    var addr = std.Io.net.IpAddress{ .ip4 = std.Io.net.Ip4Address.loopback(port) };
    var server = try addr.listen(io, .{ .kernel_backlog = 16 });
    defer server.deinit(io);
    const listen_port = server.socket.address.getPort();
    var slots = ConnectionSlots.init(max_connection_threads);
    while (true) {
        const stream = server.accept(io) catch continue;
        if (!slots.tryAcquire()) {
            stream.close(io);
            continue;
        }
        const deadline = std.Io.Clock.Timestamp.fromNow(io, .{
            .clock = .awake,
            .raw = .fromMilliseconds(header_timeout_ms),
        });
        const t = std.Thread.spawn(.{}, handleConnectionThread, .{ io, stream, listen_port, &slots, deadline }) catch {
            slots.release();
            stream.close(io);
            continue;
        };
        t.detach();
    }
}

fn handleConnectionThread(
    io: std.Io,
    stream: std.Io.net.Stream,
    listen_port: u16,
    slots: *ConnectionSlots,
    deadline: std.Io.Clock.Timestamp,
) void {
    defer slots.release();
    handleConnection(io, stream, listen_port, deadline) catch {};
}

fn receiveHead(srv: *std.http.Server, io: std.Io, ready: *std.Io.Event) std.http.Server.ReceiveHeadError!std.http.Server.Request {
    defer ready.set(io);
    return srv.receiveHead();
}

fn waitBefore(io: std.Io, pending: anytype, ready: *std.Io.Event, deadline: std.Io.Clock.Timestamp) !void {
    // Cancel and join the read before the connection or its buffers are released.
    errdefer if (pending.cancel(io)) |_| {} else |_| {};
    try ready.waitTimeout(io, .{ .deadline = deadline });
    if (deadline.durationFromNow(io).raw.nanoseconds <= 0) return error.Timeout;
}

fn receiveHeadBefore(srv: *std.http.Server, io: std.Io, deadline: std.Io.Clock.Timestamp) !std.http.Server.Request {
    var ready: std.Io.Event = .unset;
    var pending = try io.concurrent(receiveHead, .{ srv, io, &ready });
    try waitBefore(io, &pending, &ready, deadline);
    return pending.await(io);
}

fn handleConnection(io: std.Io, stream: std.Io.net.Stream, listen_port: u16, deadline: std.Io.Clock.Timestamp) !void {
    defer stream.close(io);
    setSocketTimeouts(stream.socket.handle);
    var in_buf: [65536]u8 = undefined;
    var out_buf: [65536]u8 = undefined;
    var connection_reader = stream.reader(io, &in_buf);
    var connection_writer = stream.writer(io, &out_buf);
    var srv = std.http.Server.init(&connection_reader.interface, &connection_writer.interface);

    var req = try receiveHeadBefore(&srv, io, deadline);

    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    try route(&req, io, arena.allocator(), listen_port);
}

fn route(
    req: *std.http.Server.Request,
    io: std.Io,
    alloc: std.mem.Allocator,
    listen_port: u16,
) !void {
    const method = req.head.method;
    const target = req.head.target;
    const qmark = std.mem.indexOfScalar(u8, target, '?');
    const path = if (qmark) |i| target[0..i] else target;
    const query = if (qmark) |i| target[i + 1 ..] else "";

    if (std.mem.startsWith(u8, path, "/api/") or std.mem.eql(u8, path, "/api")) {
        if (!isAllowedHost(requestHeader(req, "host"), listen_port) or
            !isAllowedOrigin(requestHeader(req, "origin"), listen_port))
        {
            return respondError(req, alloc, .forbidden, "forbidden");
        }
        if (std.mem.eql(u8, path, "/api/login")) return handleLogin(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/discover")) return handleDiscover(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/list")) return handleList(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/download")) return handleDownload(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/logout")) return handleLogout(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/upload")) return handleUpload(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/mkdir")) return handleMkdir(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/rename")) return handleRename(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/delete")) return handleDelete(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/trash")) return handleTrashList(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/trash/restore")) return handleTrashRestore(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/trash/purge")) return handleTrashPurge(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/copy")) return handleCopy(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/jobs")) return handleJobs(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/jobs/cancel")) return handleJobsCancel(req, io, alloc);
        return respondError(req, alloc, .not_found, "not found");
    }

    if (method == .GET or method == .HEAD) {
        if (web.get(path)) |asset| {
            const headers = [_]std.http.Header{
                .{ .name = "content-type", .value = asset.content_type },
                nosniff_header,
                csp_header,
                xfo_header,
                static_cache_header,
            };
            try req.respond(asset.content, .{ .status = .ok, .keep_alive = false, .extra_headers = &headers });
            return;
        }
    }
    const not_found_headers = [_]std.http.Header{
        .{ .name = "content-type", .value = "text/plain; charset=utf-8" },
        nosniff_header,
        csp_header,
        xfo_header,
    };
    try req.respond("not found", .{
        .status = .not_found,
        .keep_alive = false,
        .extra_headers = &not_found_headers,
    });
}

const ErrBody = struct { @"error": []const u8 };
const nosniff_header = std.http.Header{ .name = "x-content-type-options", .value = "nosniff" };
// Clickjacking guard: the app must never render inside a foreign frame; without
// this an attacker page could iframe loopback and drive the authenticated UI.
const csp_header = std.http.Header{ .name = "content-security-policy", .value = "frame-ancestors 'none'" };
const xfo_header = std.http.Header{ .name = "x-frame-options", .value = "DENY" };
const api_cache_header = std.http.Header{ .name = "cache-control", .value = "no-store" };
const static_cache_header = std.http.Header{ .name = "cache-control", .value = "no-cache" };
const json_headers = [_]std.http.Header{
    .{ .name = "content-type", .value = "application/json" },
    nosniff_header,
    csp_header,
    xfo_header,
    api_cache_header,
};

fn stringify(alloc: std.mem.Allocator, value: anytype) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(alloc);
    errdefer out.deinit();
    try out.writer.print("{f}", .{std.json.fmt(value, .{})});
    return out.toOwnedSlice();
}

fn respondJson(req: *std.http.Server.Request, alloc: std.mem.Allocator, status: std.http.Status, value: anytype) !void {
    const body = try stringify(alloc, value);
    try req.respond(body, .{ .status = status, .keep_alive = false, .extra_headers = &json_headers });
}

fn respondError(req: *std.http.Server.Request, alloc: std.mem.Allocator, status: std.http.Status, msg: []const u8) !void {
    return respondJson(req, alloc, status, ErrBody{ .@"error" = msg });
}

fn respondSmbError(req: *std.http.Server.Request, alloc: std.mem.Allocator, err: smb.Error) !void {
    switch (err) {
        error.InvalidPath => return respondError(req, alloc, .bad_request, "bad request"),
        error.LogonFailed => return respondError(req, alloc, .unauthorized, "unauthorized"),
        error.SigningRequired => return respondError(req, alloc, .forbidden, "SMB signing required or signature verification failed"),
        error.AccessDenied => return respondError(req, alloc, .forbidden, "forbidden"),
        error.NotFound => return respondError(req, alloc, .not_found, "not found"),
        error.Conflict => return respondError(req, alloc, .conflict, "conflict"),
        error.UnsupportedStreams => return respondError(req, alloc, .conflict, "alternate data streams cannot be safely preserved"),
        error.StreamCheckFailed => return respondError(req, alloc, .bad_gateway, "could not verify SMB data streams"),
        error.UnsafeDirectoryServer => return respondError(req, alloc, .conflict, "server cannot safely identify links; see legacy share configuration"),
        error.TrashFileTooLarge => return respondError(req, alloc, .payload_too_large, jobErrString(err)),
        error.DirectoryDeleteIncomplete, error.DirectoryRestoreIncomplete, error.CopyPublicationIncomplete, error.CopyIdentityUnavailable, error.DirectoryStagingPresent, error.DirectoryTooLarge, error.DirectoryListingTooLarge, error.InvalidRemoteName => return respondError(req, alloc, .conflict, jobErrString(err)),
        error.OutOfMemory, error.Unavailable, error.Cancelled => return respondError(req, alloc, .bad_gateway, "bad gateway"),
    }
}

fn requestHeader(req: *const std.http.Server.Request, name: []const u8) ?[]const u8 {
    var it = req.iterateHeaders();
    while (it.next()) |h| {
        if (std.ascii.eqlIgnoreCase(h.name, name)) return h.value;
    }
    return null;
}

fn isLocalHostName(host: []const u8) bool {
    if (std.ascii.eqlIgnoreCase(host, "localhost")) return true;
    if (std.mem.eql(u8, host, "127.0.0.1")) return true;
    if (std.mem.eql(u8, host, "[::1]")) return true;
    if (std.mem.eql(u8, host, "::1")) return true;
    return false;
}

fn defaultOriginPort(scheme: []const u8) ?u16 {
    if (std.ascii.eqlIgnoreCase(scheme, "http")) return 80;
    if (std.ascii.eqlIgnoreCase(scheme, "https")) return 443;
    return null;
}

fn isAllowedOrigin(origin_header: ?[]const u8, listen_port: u16) bool {
    const origin = origin_header orelse return true;
    if (std.mem.eql(u8, origin, "null")) return false;
    const uri = std.Uri.parse(origin) catch return false;
    if (!std.ascii.eqlIgnoreCase(uri.scheme, "http") and !std.ascii.eqlIgnoreCase(uri.scheme, "https")) return false;
    const host_component = uri.host orelse return false;
    var host_buf: [std.Io.net.HostName.max_len]u8 = undefined;
    const host = host_component.toRaw(&host_buf) catch return false;
    if (!isLocalHostName(host)) return false;
    const origin_port = uri.port orelse defaultOriginPort(uri.scheme) orelse return false;
    return origin_port == listen_port;
}

fn isAllowedHost(host_header: ?[]const u8, listen_port: u16) bool {
    const raw = host_header orelse return false;
    const h = std.mem.trim(u8, raw, " \t");
    if (h.len == 0) return false;
    var host_part: []const u8 = h;
    var port_part: ?[]const u8 = null;
    if (h[0] == '[') {
        const close = std.mem.indexOfScalar(u8, h, ']') orelse return false;
        host_part = h[0 .. close + 1];
        const rest = h[close + 1 ..];
        if (rest.len > 0) {
            if (rest[0] != ':') return false;
            port_part = rest[1..];
        }
    } else if (std.mem.lastIndexOfScalar(u8, h, ':')) |idx| {
        host_part = h[0..idx];
        port_part = h[idx + 1 ..];
    }
    if (!isLocalHostName(host_part)) return false;
    if (port_part) |p| {
        if (p.len == 0) return false;
        const port = std.fmt.parseInt(u16, p, 10) catch return false;
        return port == listen_port;
    }
    return listen_port == 80;
}

/// Per-read/write socket timeout (idle_timeout_ms) on every OS.
fn setSocketTimeouts(handle: std.Io.net.Socket.Handle) void {
    const timeout_ms: u32 = @intCast(idle_timeout_ms);
    if (comptime builtin.target.os.tag == .windows) {
        // Windows std.Io exposes AFD handles, not Winsock sockets; best-effort
        // only (compile-verified, runtime unverified on Windows).
        const ws2 = std.os.windows.ws2_32;
        const winsock = struct {
            extern "ws2_32" fn setsockopt(
                s: usize,
                level: i32,
                optname: i32,
                optval: *const anyopaque,
                optlen: i32,
            ) callconv(.winapi) i32;
        };
        const h: usize = @intFromPtr(handle);
        const rc_in = winsock.setsockopt(h, ws2.SOL.SOCKET, ws2.SO.RCVTIMEO, @ptrCast(&timeout_ms), @sizeOf(u32));
        const rc_out = winsock.setsockopt(h, ws2.SOL.SOCKET, ws2.SO.SNDTIMEO, @ptrCast(&timeout_ms), @sizeOf(u32));
        if (rc_in != 0 or rc_out != 0) std.debug.print("server: failed to set socket timeouts\n", .{});
    } else {
        var tv = std.posix.timeval{ .sec = @intCast(@divTrunc(idle_timeout_ms, 1000)), .usec = 0 };
        const bytes = std.mem.asBytes(&tv);
        std.posix.setsockopt(handle, std.posix.SOL.SOCKET, std.posix.SO.RCVTIMEO, bytes) catch |err| {
            std.debug.print("server: failed to set SO_RCVTIMEO: {s}\n", .{@errorName(err)});
        };
        std.posix.setsockopt(handle, std.posix.SOL.SOCKET, std.posix.SO.SNDTIMEO, bytes) catch |err| {
            std.debug.print("server: failed to set SO_SNDTIMEO: {s}\n", .{@errorName(err)});
        };
    }
}

fn jsonContentType(req: *const std.http.Server.Request) bool {
    const ct = requestHeader(req, "content-type") orelse return false;
    const semi = std.mem.indexOfScalar(u8, ct, ';') orelse ct.len;
    const media = std.mem.trim(u8, ct[0..semi], " \t");
    return std.ascii.eqlIgnoreCase(media, "application/json");
}

const BodyRead = union(enum) {
    body: []u8,
    too_large: void,
    bad: void,
    oom: void,
};

fn readBodyChecked(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !BodyRead {
    if (req.head.content_length) |len| {
        if (len > max_json_body_bytes) return .too_large;
    }
    const deadline = std.Io.Clock.Timestamp.fromNow(io, .{ .clock = .awake, .raw = .fromMilliseconds(body_timeout_ms) });
    var ready: std.Io.Event = .unset;
    var pending = try io.concurrent(readBody, .{ req, alloc, io, &ready });
    try waitBefore(io, &pending, &ready, deadline);
    return pending.await(io);
}

fn readBody(req: *std.http.Server.Request, alloc: std.mem.Allocator, io: std.Io, ready: *std.Io.Event) std.Io.Cancelable!BodyRead {
    defer ready.set(io);
    var tmp: [4096]u8 = undefined;
    const reader = req.readerExpectContinue(&tmp) catch return .bad;
    const body = reader.allocRemaining(alloc, .limited(max_json_body_bytes)) catch |err| switch (err) {
        error.StreamTooLong => return .too_large,
        error.OutOfMemory => return .oom,
        else => return .bad,
    };
    return .{ .body = body };
}

fn bearerToken(req: *const std.http.Server.Request, out: *[32]u8) bool {
    const auth = requestHeader(req, "authorization") orelse return false;
    if (auth.len < 7) return false;
    if (!std.ascii.eqlIgnoreCase(auth[0..6], "bearer")) return false;
    if (auth[6] != ' ') return false;
    const hex = std.mem.trim(u8, auth[7..], " \t");
    if (hex.len != 64) return false;
    _ = std.fmt.hexToBytes(out, hex) catch return false;
    return true;
}

fn hasControl(s: []const u8) bool {
    for (s) |c| if (c < 0x20 or c == 0x7f) return true;
    return false;
}

fn handleLogin(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };

    const LoginReq = struct {
        server: []const u8,
        domain: []const u8 = "",
        user: []const u8,
        password: []const u8,
    };
    var parsed = std.json.parseFromSlice(LoginReq, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    const body_req = parsed.value;
    defer if (body_req.password.len > 0) zeroize(@constCast(body_req.password));

    if (body_req.server.len == 0 or body_req.server.len > 1024 or hasControl(body_req.server) or
        !std.unicode.utf8ValidateSlice(body_req.user) or !std.unicode.utf8ValidateSlice(body_req.domain) or
        std.mem.indexOfScalar(u8, body_req.user, 0) != null or
        std.mem.indexOfScalar(u8, body_req.domain, 0) != null or
        std.mem.indexOfScalar(u8, body_req.password, 0) != null)
        return respondError(req, alloc, .bad_request, "bad request");

    const smb_creds = smb.Creds{
        .server = body_req.server,
        .domain = body_req.domain,
        .user = body_req.user,
        .password = body_req.password,
    };
    if (!beginLogin(io)) return respondError(req, alloc, .too_many_requests, "too many attempts");
    const shares = smb.enumShares(alloc, smb_creds) catch |err| {
        finishLogin(io, err == error.LogonFailed or err == error.SigningRequired);
        return respondSmbError(req, alloc, err);
    };
    finishLogin(io, false);

    var token: [32]u8 = undefined;
    io.randomSecure(&token) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const token_hex = std.fmt.bytesToHex(token, .lower);

    const stored_creds = dupCreds(std.heap.page_allocator, smb_creds) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    if (!sessions.insert(io, token, stored_creds, nowMs(io)))
        return respondError(req, alloc, .bad_gateway, "too many sessions");

    const LoginResp = struct { token: []const u8, shares: []const smb.Share };
    return respondJson(req, alloc, .ok, LoginResp{ .token = token_hex[0..], .shares = shares });
}

fn handleDiscover(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    if (!std.mem.eql(u8, requestHeader(req, "x-smbwebclient-discover") orelse "", "1"))
        return respondError(req, alloc, .forbidden, "forbidden");
    if (!tryClaimDiscover(io)) return respondError(req, alloc, .too_many_requests, "too many requests");
    const servers = discover.discover(alloc, io, 4_000) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    defer {
        for (servers) |s| {
            alloc.free(s.name);
            alloc.free(s.address);
        }
        alloc.free(servers);
    }
    const Resp = struct { servers: []const discover.Found };
    return respondJson(req, alloc, .ok, Resp{ .servers = servers });
}

fn handleList(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return respondError(req, alloc, .unauthorized, "unauthorized");
    const creds_opt = sessions.copy(io, token, alloc, nowMs(io)) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const creds = creds_opt orelse return respondError(req, alloc, .unauthorized, "unauthorized");
    defer if (creds.password.len > 0) zeroize(creds.password);

    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const path = (queryParam(alloc, query, "path") catch return respondError(req, alloc, .bad_request, "bad request")) orelse "";
    const entries = smb.list(alloc, toSmb(&creds), share, path) catch |err| return respondSmbError(req, alloc, err);

    const ListResp = struct { entries: []const smb.Entry };
    return respondJson(req, alloc, .ok, ListResp{ .entries = entries });
}

fn handleDownload(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    var token: [32]u8 = undefined;
    var params = query;
    var form_body: ?[]u8 = null;
    defer if (form_body) |body| zeroize(body);
    switch (req.head.method) {
        .GET => {
            if (!bearerToken(req, &token)) return respondError(req, alloc, .unauthorized, "unauthorized");
        },
        .POST => {
            const ct = requestHeader(req, "content-type") orelse "";
            if (!std.ascii.eqlIgnoreCase(ct, "application/x-www-form-urlencoded"))
                return respondError(req, alloc, .bad_request, "expected application/x-www-form-urlencoded");
            form_body = switch (try readBodyChecked(req, io, alloc)) {
                .body => |body| body,
                .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
                .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
            };
            params = form_body.?;
            const hex = (queryParam(alloc, params, "token") catch null) orelse
                return respondError(req, alloc, .unauthorized, "unauthorized");
            defer zeroize(hex);
            if (hex.len != 64) return respondError(req, alloc, .unauthorized, "unauthorized");
            _ = std.fmt.hexToBytes(&token, hex) catch
                return respondError(req, alloc, .unauthorized, "unauthorized");
        },
        else => return respondError(req, alloc, .bad_request, "bad request"),
    }
    const creds_opt = sessions.copy(io, token, alloc, nowMs(io)) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const creds = creds_opt orelse return respondError(req, alloc, .unauthorized, "unauthorized");
    defer if (creds.password.len > 0) zeroize(creds.password);

    const share = (queryParam(alloc, params, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const path = (queryParam(alloc, params, "path") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");

    var file = smb.openDownload(alloc, toSmb(&creds), share, path) catch |err| return respondSmbError(req, alloc, err);
    defer file.close();

    const chunk = alloc.alloc(u8, download_chunk_bytes) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const disposition = contentDisposition(alloc, path) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const headers = [_]std.http.Header{
        .{ .name = "content-type", .value = "application/octet-stream" },
        .{ .name = "content-disposition", .value = disposition },
        nosniff_header,
        csp_header,
        xfo_header,
        api_cache_header,
    };
    var wbuf: [32 * 1024]u8 = undefined;
    var bw = try req.respondStreaming(&wbuf, .{
        .content_length = file.size,
        .respond_options = .{ .status = .ok, .keep_alive = false, .extra_headers = &headers },
    });

    var offset: u64 = 0;
    while (offset < file.size) {
        const remaining = file.size - offset;
        const want: usize = if (remaining < chunk.len) @intCast(remaining) else chunk.len;
        const n = file.readAt(chunk[0..want], offset) catch return;
        if (n == 0) return;
        bw.writer.writeAll(chunk[0..n]) catch return;
        offset += @intCast(n);
    }
    bw.end() catch return;
}

fn handleLogout(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return respondError(req, alloc, .unauthorized, "unauthorized");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    switch (try readBodyChecked(req, io, alloc)) {
        .body => {},
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    }
    // Cancel active jobs and remove the session atomically under jobs_mu
    // (lock order jobs_mu -> sessions.mu); respond without waiting for workers.
    var removed = false;
    {
        jobs_mu.lockUncancelable(io);
        defer jobs_mu.unlock(io);
        const now = nowMs(io);
        cancelJobsForOwnerLocked(token, now);
        removed = sessions.remove(io, token, now);
    }
    if (!removed) return respondError(req, alloc, .unauthorized, "unauthorized");
    const OkResp = struct { ok: bool };
    return respondJson(req, alloc, .ok, OkResp{ .ok = true });
}

const AuthInfo = struct {
    creds: Creds,
    token: [32]u8,
};

const AuthResult = union(enum) {
    ok: AuthInfo,
    unauthorized: void,
    server_error: void,
};

fn authRequest(req: *const std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) AuthResult {
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return .unauthorized;
    const creds_opt = sessions.copy(io, token, alloc, nowMs(io)) catch return .server_error;
    const creds = creds_opt orelse return .unauthorized;
    return .{ .ok = .{ .creds = creds, .token = token } };
}

fn formatIsoUtc(alloc: std.mem.Allocator, epoch_secs: i64) ![]u8 {
    const secs: u64 = if (epoch_secs > 0) @intCast(epoch_secs) else 0;
    const es: std.time.epoch.EpochSeconds = .{ .secs = secs };
    const yd = es.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();
    const ds = es.getDaySeconds();
    return std.fmt.allocPrint(alloc, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
        yd.year,
        md.month.numeric(),
        @as(u32, md.day_index) + 1,
        ds.getHoursIntoDay(),
        ds.getMinutesIntoHour(),
        ds.getSecondsIntoMinute(),
    });
}

fn deletedByField(alloc: std.mem.Allocator, creds: *const Creds) ![]u8 {
    if (creds.domain.len == 0) return alloc.dupe(u8, creds.user);
    return std.fmt.allocPrint(alloc, "{s}\\{s}", .{ creds.domain, creds.user });
}

fn handleUpload(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |a| a.creds,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);

    // Content-Length required and capped before opening SMB.
    const cl = req.head.content_length orelse
        return respondError(req, alloc, .bad_request, "content-length required");
    if (req.head.transfer_encoding != .none)
        return respondError(req, alloc, .bad_request, "bad request");
    if (cl > max_upload_bytes)
        return respondError(req, alloc, .payload_too_large, "payload too large");

    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const path = (queryParam(alloc, query, "path") catch return respondError(req, alloc, .bad_request, "bad request")) orelse "";
    const name = (queryParam(alloc, query, "name") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");

    var rand: [8]u8 = undefined;
    io.randomSecure(&rand) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const suffix = std.fmt.bytesToHex(rand, .lower);
    const temp_name = std.fmt.allocPrint(alloc, ".smbwebclient-tmp-{s}", .{suffix[0..]}) catch
        return respondError(req, alloc, .bad_gateway, "request failed");

    var upload = smb.openUpload(alloc, toSmb(&creds), share, path, name, temp_name) catch |err| {
        if (err == error.Conflict) {
            // Do not drain the body: the connection closes right after this
            // response, and draining would let the client pin a connection
            // slot for up to max_upload_bytes of forced reads.
            return respondError(req, alloc, .conflict, "conflict");
        }
        return respondSmbError(req, alloc, err);
    };
    defer upload.abort();

    const chunk = alloc.alloc(u8, upload.chunkSize()) catch {
        upload.abort();
        return respondError(req, alloc, .bad_gateway, "request failed");
    };
    var scratch: [16 * 1024]u8 = undefined;
    const reader = req.readerExpectContinue(&scratch) catch {
        upload.abort();
        return respondError(req, alloc, .bad_request, "bad request");
    };

    var total: u64 = 0;
    var early_eof = false;
    while (total < cl) {
        const remaining = cl - total;
        const want: usize = if (remaining < chunk.len) @intCast(remaining) else chunk.len;
        const n = reader.readSliceShort(chunk[0..want]) catch {
            early_eof = true;
            break;
        };
        if (n == 0) {
            early_eof = true;
            break;
        }
        upload.write(chunk[0..n]) catch |err| {
            upload.abort();
            return respondSmbError(req, alloc, err);
        };
        total += @intCast(n);
    }
    if (early_eof) {
        upload.abort();
        respondError(req, alloc, .bad_request, "bad request") catch {};
        return;
    }

    upload.finish(cl) catch |err| return respondSmbError(req, alloc, err);

    const Resp = struct { ok: bool, name: []const u8, size: u64 };
    return respondJson(req, alloc, .ok, Resp{ .ok = true, .name = name, .size = cl });
}

fn handleMkdir(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |a| a.creds,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, path: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    smb.mkdir(alloc, toSmb(&creds), parsed.value.share, parsed.value.path) catch |err|
        return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn handleRename(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |a| a.creds,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, from: []const u8, to: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    smb.rename(alloc, toSmb(&creds), parsed.value.share, parsed.value.from, parsed.value.to) catch |err|
        return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn handleDelete(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const auth = switch (authRequest(req, io, alloc)) {
        .ok => |a| a,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    const creds = auth.creds;
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, path: []const u8, is_dir: ?bool = null };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();

    var id_bytes: [16]u8 = undefined;
    io.randomSecure(&id_bytes) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const is_dir = parsed.value.is_dir orelse (smb.statPath(alloc, toSmb(&creds), parsed.value.share, parsed.value.path) catch |err| return respondSmbError(req, alloc, err)).is_dir;
    if (is_dir) {
        const cp = smb.validatePublicPath(alloc, parsed.value.path) catch return respondError(req, alloc, .bad_request, "bad request");
        if (cp.len == 0) return respondError(req, alloc, .bad_request, "bad request");
        const job = allocJob(id_bytes, auth.token, creds, parsed.value.share, cp, "", "", .trash_dir, nowMs(io)) catch return respondError(req, alloc, .bad_gateway, "request failed");
        return enqueueJob(req, io, alloc, job);
    }
    const deleted_at = formatIsoUtc(alloc, std.Io.Clock.real.now(io).toSeconds()) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const deleted_by = deletedByField(alloc, &creds) catch
        return respondError(req, alloc, .bad_gateway, "request failed");

    var progress: smb.Progress = .{};
    const cancel: std.atomic.Value(bool) = .init(false);
    const result = blk: {
        const lock = trashLock(&creds, parsed.value.share);
        if (!lock.tryLock()) return respondError(req, alloc, .conflict, "trash is busy; retry when the current operation finishes");
        defer lock.unlock(io);
        break :blk smb.captureFile(alloc, io, toSmb(&creds), parsed.value.share, parsed.value.path, trash_root_path, id_bytes, .{
            .original_path = "",
            .deleted_at = deleted_at,
            .deleted_by = deleted_by,
        }, max_upload_bytes, &progress, &cancel);
    };
    const id = result catch |err| return respondSmbError(req, alloc, err);
    const Resp = struct { ok: bool, id: []const u8 };
    return respondJson(req, alloc, .ok, Resp{ .ok = true, .id = id });
}

fn handleTrashList(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |a| a.creds,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const entries = smb.trashList(alloc, io, toSmb(&creds), share, trash_root_path) catch |err|
        return respondSmbError(req, alloc, err);
    const Resp = struct { entries: []const smb.TrashEntry };
    return respondJson(req, alloc, .ok, Resp{ .entries = entries });
}

fn handleTrashRestore(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const auth = switch (authRequest(req, io, alloc)) {
        .ok => |a| a,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    const creds = auth.creds;
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, id: []const u8, is_dir: bool = false, original_path: []const u8 = "" };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    if (!smb.validTrashId(parsed.value.id)) return respondError(req, alloc, .bad_request, "bad request");

    if (parsed.value.is_dir) {
        var id_bytes: [16]u8 = undefined;
        io.randomSecure(&id_bytes) catch return respondError(req, alloc, .bad_gateway, "request failed");
        // Destination path is display-only; restoration always uses stored metadata.
        const display = smb.validatePublicPath(alloc, parsed.value.original_path) catch "";
        const job = allocJob(id_bytes, auth.token, creds, parsed.value.share, parsed.value.id, parsed.value.share, display, .restore_dir, nowMs(io)) catch return respondError(req, alloc, .bad_gateway, "request failed");
        return enqueueJob(req, io, alloc, job);
    }
    var op_err: ?smb.Error = null;
    {
        const lock = trashLock(&creds, parsed.value.share);
        if (!lock.tryLock()) return respondError(req, alloc, .conflict, "trash is busy; retry when the current operation finishes");
        defer lock.unlock(io);
        smb.restore(alloc, io, toSmb(&creds), parsed.value.share, trash_root_path, parsed.value.id) catch |err| {
            op_err = err;
        };
    }
    if (op_err) |err| return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn handleTrashPurge(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |a| a.creds,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, id: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    if (!smb.validTrashId(parsed.value.id)) return respondError(req, alloc, .bad_request, "bad request");

    var op_err: ?smb.Error = null;
    {
        const lock = trashLock(&creds, parsed.value.share);
        if (!lock.tryLock()) return respondError(req, alloc, .conflict, "trash is busy; retry when the current operation finishes");
        defer lock.unlock(io);
        smb.purge(alloc, io, toSmb(&creds), parsed.value.share, trash_root_path, parsed.value.id) catch |err| {
            op_err = err;
        };
    }
    if (op_err) |err| return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn parentDirPath(cp: []const u8) []const u8 {
    if (std.mem.lastIndexOfScalar(u8, cp, '\\')) |idx| return cp[0..idx];
    return "";
}

fn handleCopy(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    // C6 order: auth 401 -> method/CT/parse 400 -> cap 413.
    const auth = switch (authRequest(req, io, alloc)) {
        .ok => |a| a,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    const creds = auth.creds;
    const owner = auth.token;
    defer if (creds.password.len > 0) zeroize(creds.password);

    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct {
        from_share: []const u8,
        from_path: []const u8,
        to_share: []const u8,
        to_path: []const u8,
    };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    const r = parsed.value;

    if (!smb.validShareName(r.from_share) or !smb.validShareName(r.to_share))
        return respondError(req, alloc, .bad_request, "bad request");
    const from_cp = smb.validatePublicPath(alloc, r.from_path) catch
        return respondError(req, alloc, .bad_request, "bad request");
    const to_cp = smb.validatePublicPath(alloc, r.to_path) catch
        return respondError(req, alloc, .bad_request, "bad request");
    if (to_cp.len == 0) return respondError(req, alloc, .bad_request, "bad request");
    if (!smb.validNewName(smb.lastSegment(to_cp)))
        return respondError(req, alloc, .bad_request, "bad request");

    // Step 3: active caps precheck (authoritative recheck at insert).
    var saturated = false;
    {
        jobs_mu.lockUncancelable(io);
        defer jobs_mu.unlock(io);
        sweepJobsLocked(io, nowMs(io));
        saturated = activeCapsExceededLocked(owner);
    }
    if (saturated) return respondError(req, alloc, .service_unavailable, "service unavailable");

    // Step 4: SMB prechecks (advisory; worker re-stats authoritatively).
    const from_info = smb.statPath(alloc, toSmb(&creds), r.from_share, from_cp) catch |err|
        return respondSmbError(req, alloc, err);
    if (from_info.reparse or (from_info.is_dir and std.ascii.eqlIgnoreCase(r.from_share, r.to_share) and
        smb.copyIntoSelf(from_cp, to_cp))) return respondError(req, alloc, .bad_request, "bad request");

    const parent = parentDirPath(to_cp);
    const parent_info = smb.statPath(alloc, toSmb(&creds), r.to_share, parent) catch |err|
        return respondSmbError(req, alloc, err);
    if (parent_info.reparse or !parent_info.is_dir)
        return respondError(req, alloc, .bad_request, "bad request");

    if (smb.statPath(alloc, toSmb(&creds), r.to_share, to_cp)) |_| {
        return respondError(req, alloc, .conflict, "conflict");
    } else |err| {
        if (err != error.NotFound) return respondSmbError(req, alloc, err);
    }

    var id_bytes: [16]u8 = undefined;
    io.randomSecure(&id_bytes) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const created_ms = nowMs(io);
    const kind: JobKind = if (from_info.is_dir) .dir else .file;
    const job = allocJob(id_bytes, owner, creds, r.from_share, from_cp, r.to_share, to_cp, kind, created_ms) catch
        return respondError(req, alloc, .bad_gateway, "request failed");

    return enqueueJob(req, io, alloc, job);
}

fn enqueueJob(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, job: *Job) !void {
    const id_bytes = job.id;
    const owner = job.owner;
    const InsertResult = enum { ok, saturated, oom, unauthorized, no_workers };
    var insert_result: InsertResult = .ok;
    var free_job = true;
    {
        jobs_mu.lockUncancelable(io);
        defer jobs_mu.unlock(io);
        const now = nowMs(io);
        sweepJobsLocked(io, now);
        if (!sessions.exists(io, owner, now)) {
            insert_result = .unauthorized;
        } else if (activeCapsExceededLocked(owner) or !ensureRetainedRoomLocked(owner)) {
            insert_result = .saturated;
        } else {
            jobs.put(std.heap.page_allocator, id_bytes, job) catch {
                insert_result = .oom;
            };
            if (insert_result == .ok) {
                free_job = false; // map owns it now
                if (!ensureWorkersStartedLocked(io)) {
                    if (jobs.fetchRemove(id_bytes)) |kv| destroyJob(kv.value);
                    insert_result = .no_workers;
                } else {
                    job_queue.append(std.heap.page_allocator, id_bytes) catch {
                        if (jobs.fetchRemove(id_bytes)) |kv| destroyJob(kv.value);
                        insert_result = .oom;
                    };
                    if (insert_result == .ok) jobs_cond.signal(io);
                }
            }
        }
    }
    if (insert_result != .ok) {
        if (free_job) destroyJob(job);
        return switch (insert_result) {
            .saturated, .no_workers => respondError(req, alloc, .service_unavailable, "service unavailable"),
            .unauthorized => respondError(req, alloc, .unauthorized, "unauthorized"),
            .oom => respondError(req, alloc, .bad_gateway, "request failed"),
            .ok => unreachable,
        };
    }

    const id_hex = std.fmt.bytesToHex(id_bytes, .lower);
    const Resp = struct { job_id: []const u8 };
    return respondJson(req, alloc, .accepted, Resp{ .job_id = id_hex[0..] });
}

fn validJobId(id: []const u8) bool {
    if (id.len != 32) return false;
    for (id) |ch| if (!std.ascii.isDigit(ch) and !(ch >= 'a' and ch <= 'f')) return false;
    return true;
}

test "job IDs are independent of trash entry names" {
    try std.testing.expect(validJobId("0123456789abcdef0123456789abcdef"));
    try std.testing.expect(!validJobId("x-file-0123456789abcdef0123456789abcdef"));
}

fn handleJobs(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    const auth = switch (authRequest(req, io, alloc)) {
        .ok => |a| a,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    const creds = auth.creds;
    const owner = auth.token;
    defer if (creds.password.len > 0) zeroize(creds.password);

    const id_param = queryParam(alloc, query, "id") catch
        return respondError(req, alloc, .bad_request, "bad request");
    if (id_param) |id| {
        if (!validJobId(id)) return respondError(req, alloc, .bad_request, "bad request");
        var key: [16]u8 = undefined;
        _ = std.fmt.hexToBytes(&key, id) catch return respondError(req, alloc, .bad_request, "bad request");
        var resp_opt: ?JobResp = null;
        var found = false;
        var oom = false;
        {
            jobs_mu.lockUncancelable(io);
            defer jobs_mu.unlock(io);
            sweepJobsLocked(io, nowMs(io));
            if (jobs.get(key)) |job| {
                if (std.mem.eql(u8, owner[0..], job.owner[0..])) {
                    found = true;
                    if (jobToResp(alloc, job)) |resp| {
                        resp_opt = resp;
                    } else |_| {
                        oom = true;
                    }
                }
            }
        }
        if (oom) return respondError(req, alloc, .bad_gateway, "request failed");
        if (!found or resp_opt == null) return respondError(req, alloc, .not_found, "not found");
        return respondJson(req, alloc, .ok, resp_opt.?);
    }

    const ListItem = struct { created_ms: i64, resp: JobResp };
    var items: std.ArrayList(ListItem) = .empty;
    var oom = false;
    {
        jobs_mu.lockUncancelable(io);
        defer jobs_mu.unlock(io);
        sweepJobsLocked(io, nowMs(io));
        var it = jobs.iterator();
        while (it.next()) |e| {
            const job = e.value_ptr.*;
            if (!std.mem.eql(u8, owner[0..], job.owner[0..])) continue;
            const resp = jobToResp(alloc, job) catch {
                oom = true;
                break;
            };
            items.append(alloc, .{ .created_ms = job.created_ms, .resp = resp }) catch {
                oom = true;
                break;
            };
        }
    }
    if (oom) return respondError(req, alloc, .bad_gateway, "request failed");
    std.mem.sort(ListItem, items.items, {}, struct {
        fn lessThan(_: void, a: ListItem, b: ListItem) bool {
            return a.created_ms > b.created_ms;
        }
    }.lessThan);
    var resps: std.ArrayList(JobResp) = .empty;
    for (items.items) |item| {
        resps.append(alloc, item.resp) catch return respondError(req, alloc, .bad_gateway, "request failed");
    }
    const ListResp = struct { jobs: []const JobResp };
    return respondJson(req, alloc, .ok, ListResp{ .jobs = resps.items });
}

fn handleJobsCancel(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const auth = switch (authRequest(req, io, alloc)) {
        .ok => |a| a,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    const creds = auth.creds;
    const owner = auth.token;
    defer if (creds.password.len > 0) zeroize(creds.password);

    const body = switch (try readBodyChecked(req, io, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { id: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    if (!validJobId(parsed.value.id)) return respondError(req, alloc, .bad_request, "bad request");
    var key: [16]u8 = undefined;
    _ = std.fmt.hexToBytes(&key, parsed.value.id) catch
        return respondError(req, alloc, .bad_request, "bad request");

    var state_slice: ?[]const u8 = null;
    var not_found = false;
    {
        jobs_mu.lockUncancelable(io);
        defer jobs_mu.unlock(io);
        const now = nowMs(io);
        sweepJobsLocked(io, now);
        if (jobs.get(key)) |job| {
            if (!std.mem.eql(u8, owner[0..], job.owner[0..])) {
                not_found = true;
            } else {
                if (jobIsActive(job.state)) {
                    job.cancel.store(true, .release);
                    if (job.state == .queued) {
                        job.state = .cancelled;
                        job.finished_ms = now;
                        job.err_msg = null;
                        clearJobCredsLocked(job);
                    } else if (job.state == .running) {
                        job.state = .cancelling;
                    }
                }
                state_slice = @tagName(job.state);
            }
        } else not_found = true;
    }
    if (not_found or state_slice == null) return respondError(req, alloc, .not_found, "not found");
    const Resp = struct { ok: bool, state: []const u8 };
    return respondJson(req, alloc, .ok, Resp{ .ok = true, .state = state_slice.? });
}

fn percentDecode(allocator: std.mem.Allocator, s: []const u8, plus_as_space: bool) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var i: usize = 0;
    while (i < s.len) {
        const c = s[i];
        if (c == '%') {
            if (i + 2 >= s.len) return error.InvalidEncoding;
            const hi = hexVal(s[i + 1]) orelse return error.InvalidEncoding;
            const lo = hexVal(s[i + 2]) orelse return error.InvalidEncoding;
            try out.append(allocator, (hi << 4) | lo);
            i += 3;
        } else if (c == '+' and plus_as_space) {
            try out.append(allocator, ' ');
            i += 1;
        } else {
            try out.append(allocator, c);
            i += 1;
        }
    }
    return out.toOwnedSlice(allocator);
}

fn hexVal(c: u8) ?u8 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => null,
    };
}

fn queryParam(allocator: std.mem.Allocator, query: []const u8, name: []const u8) !?[]u8 {
    var it = std.mem.splitScalar(u8, query, '&');
    while (it.next()) |pair| {
        if (pair.len == 0) continue;
        const eq = std.mem.indexOfScalar(u8, pair, '=');
        const raw_k = if (eq) |idx| pair[0..idx] else pair;
        const raw_v = if (eq) |idx| pair[idx + 1 ..] else "";
        const k = try percentDecode(allocator, raw_k, false);
        defer allocator.free(k);
        if (std.mem.eql(u8, k, name)) return try percentDecode(allocator, raw_v, true);
    }
    return null;
}

fn isAttrChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or switch (c) {
        '!', '#', '$', '&', '+', '-', '.', '^', '_', '`', '|', '~' => true,
        else => false,
    };
}

fn contentDisposition(alloc: std.mem.Allocator, path: []const u8) ![]u8 {
    var trimmed = std.mem.trimEnd(u8, path, "/\\");
    if (trimmed.len == 0) trimmed = "file";
    var base = trimmed;
    if (std.mem.lastIndexOfAny(u8, trimmed, "/\\")) |idx| base = trimmed[idx + 1 ..];
    if (base.len == 0) base = "file";

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    try out.appendSlice(alloc, "attachment; filename*=UTF-8''");
    const hex = "0123456789ABCDEF";
    for (base) |c| {
        if (isAttrChar(c)) {
            try out.append(alloc, c);
        } else {
            try out.appendSlice(alloc, &.{ '%', hex[c >> 4], hex[c & 0x0f] });
        }
    }
    return out.toOwnedSlice(alloc);
}

test "clearJobCredsLocked is idempotent" {
    var job: Job = .{
        .id = undefined,
        .owner = undefined,
        .creds = try dupCreds(std.heap.page_allocator, .{
            .server = "srv",
            .domain = "dom",
            .user = "usr",
            .password = "secret",
        }),
        .from_share = &.{},
        .from_path = &.{},
        .to_share = &.{},
        .to_path = &.{},
        .kind = .file,
        .created_ms = 0,
    };
    clearJobCredsLocked(&job);
    try std.testing.expectEqual(@as(usize, 0), job.creds.server.len);
    try std.testing.expectEqual(@as(usize, 0), job.creds.domain.len);
    try std.testing.expectEqual(@as(usize, 0), job.creds.user.len);
    try std.testing.expectEqual(@as(usize, 0), job.creds.password.len);
    clearJobCredsLocked(&job);
    try std.testing.expectEqual(@as(usize, 0), job.creds.password.len);
}

test "percentDecode and queryParam" {
    const alloc = std.testing.allocator;
    const share = (try queryParam(alloc, "share=Mi%20Share&path=a%2Fb+c", "share")).?;
    defer alloc.free(share);
    try std.testing.expectEqualStrings("Mi Share", share);
    const path = (try queryParam(alloc, "share=Mi%20Share&path=a%2Fb+c", "path")).?;
    defer alloc.free(path);
    try std.testing.expectEqualStrings("a/b c", path);
    try std.testing.expect((try queryParam(alloc, "share=x", "path")) == null);
    try std.testing.expectError(error.InvalidEncoding, queryParam(alloc, "share=%zz", "share"));
}
