/* Application-side adapter for the public libsmb2 raw file operations. */
#include "config.h"
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include <errno.h>
#include <time.h>
#ifndef _WIN32
#include <poll.h>
#endif
#include "compat.h"
#include "smb2.h"
#include "libsmb2.h"
#include "libsmb2-raw.h"

struct capture_dirent {
    uint64_t inode;
    uint32_t attributes;
    char name[4097];
};

typedef int (*directory_visit)(void *, const char *, uint64_t, uint64_t, uint32_t, uint32_t);

struct reply {
    int done, status, extra_streams, directory, supports_reparse;
    struct capture_dirent *dirent;
    directory_visit visit;
    void *visitor_data;
    int invalid_name, stopped;
    smb2_file_id id;
    uint32_t attributes;
};

static void complete(struct smb2_context *ctx, int status, void *data, void *opaque) {
    struct reply *r = opaque;
    (void)ctx;
    (void)data;
    r->status = status;
    r->done = 1;
}

static void opened(struct smb2_context *ctx, int status, void *data, void *opaque) {
    struct reply *r = opaque;
    if (!status && data) {
        struct smb2_create_reply *rep = data;
        memcpy(r->id, rep->file_id, sizeof(r->id));
        r->attributes = rep->file_attributes;
    } else if (!status) {
        status = SMB2_STATUS_UNSUCCESSFUL;
    }
    complete(ctx, status, data, opaque);
}

static void streams_checked(struct smb2_context *ctx, int status, void *data, void *opaque) {
    struct reply *r = opaque;
    if (!status && data) {
        struct smb2_query_info_reply *rep = data;
        struct smb2_file_stream_info *stream = rep->output_buffer;
        if (!stream && r->directory && !rep->output_buffer_length) {
            /* An ordinary directory has no default data stream. */
        } else if (!stream || (stream->stream_name_length && !stream->stream_name))
            status = SMB2_STATUS_UNSUCCESSFUL;
        else if (stream->next_entry_offset ||
                 (stream->stream_name_length && strcmp(stream->stream_name, "::$DATA")))
            r->extra_streams = 1;
        if (stream) smb2_free_data(ctx, stream);
    } else if (!status) {
        status = SMB2_STATUS_UNSUCCESSFUL;
    }
    complete(ctx, status, data, opaque);
}

static void fs_attributes(struct smb2_context *ctx, int status, void *data, void *opaque) {
    struct reply *r = opaque;
    if (!status && data) {
        struct smb2_query_info_reply *rep = data;
        struct smb2_file_fs_attribute_info *info = rep->output_buffer;
        if (info) {
            r->supports_reparse = !!(info->filesystem_attributes & 0x80); /* FILE_SUPPORTS_REPARSE_POINTS */
            smb2_free_data(ctx, info);
        }
    }
    complete(ctx, status, data, opaque);
}

static uint32_t wire32(const uint8_t *p) {
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

/* Validate before libsmb2's converter can replace malformed surrogates. */
int smbwebclient_valid_utf16_name(const uint8_t *p, size_t len) {
    if (!len || len % 2) return 0;
    for (size_t i = 0; i < len; i += 2) {
        uint16_t u = (uint16_t)p[i] | (uint16_t)p[i + 1] << 8;
        if (!u || (u >= 0xdc00 && u < 0xe000)) return 0;
        if (u >= 0xd800 && u < 0xdc00) {
            i += 2;
            if (i >= len || p[i + 1] < 0xdc || p[i + 1] >= 0xe0) return 0;
        }
    }
    return 1;
}

static void directory_entry(struct smb2_context *ctx, int status, void *data, void *opaque) {
    struct reply *r = opaque;
    if (!status && data) {
        struct smb2_query_directory_reply *rep = data;
        struct smb2_iovec vec = { .buf = rep->output_buffer, .len = rep->output_buffer_length };
        if (!vec.buf || vec.len > 65536) status = SMB2_STATUS_UNSUCCESSFUL;
        while (!status) {
            if (vec.len < 80) { status = SMB2_STATUS_UNSUCCESSFUL; break; }
            uint32_t next = wire32(vec.buf);
            uint32_t len = wire32(vec.buf + 60);
            if (next && (next < 80 || next >= vec.len)) { status = SMB2_STATUS_UNSUCCESSFUL; break; }
            struct smb2_iovec one = { .buf = vec.buf, .len = next ? next : vec.len };
            if (len > one.len - 80 || !smbwebclient_valid_utf16_name(one.buf + 80, len)) {
                r->invalid_name = 1;
                status = SMB2_STATUS_UNSUCCESSFUL;
                break;
            }
            struct smb2_fileidfulldirectoryinformation info = {0};
            if (smb2_decode_fileidfulldirectoryinformation(ctx, &info, &one) || !info.name) {
                status = SMB2_STATUS_UNSUCCESSFUL;
            } else if (r->visit) {
                r->stopped = r->visit(r->visitor_data, info.name, info.end_of_file,
                                      (uint64_t)info.last_write_time.tv_sec, info.file_attributes, info.ea_size);
            } else if (next || strlen(info.name) >= sizeof(r->dirent->name)) {
                status = SMB2_STATUS_UNSUCCESSFUL;
            } else {
                r->dirent->inode = info.file_id;
                r->dirent->attributes = info.file_attributes;
                strcpy(r->dirent->name, info.name);
            }
            free((void *)info.name);
            if (!next || r->stopped) break;
            vec.buf += next;
            vec.len -= next;
        }
    } else if (!status) {
        status = SMB2_STATUS_UNSUCCESSFUL;
    }
    complete(ctx, status, data, opaque);
}

/* The caller owns a dedicated connection. On a failed wait destroy it before
   returning: a queued callback must never outlive its stack-owned reply. */
static uint64_t monotonic_ms(void) {
#ifdef _WIN32
    return GetTickCount64();
#else
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) return 0;
    return (uint64_t)ts.tv_sec * 1000 + (uint64_t)ts.tv_nsec / 1000000;
#endif
}

static int exchange(struct smb2_context **ctx, struct smb2_pdu *pdu, struct reply *r) {
    if (!pdu) return -EIO;
    smb2_queue_pdu(*ctx, pdu);
    uint64_t start = monotonic_ms();
    while (!r->done) {
        uint64_t now = monotonic_ms();
        if (!start || !now || now - start >= 30000) break;
        struct pollfd fd = {0};
        fd.fd = smb2_get_fd(*ctx);
        fd.events = smb2_which_events(*ctx);
        int rc = poll(&fd, 1, 1000);
        if (rc < 0 && errno != EINTR) break;
        if (rc > 0 && smb2_service(*ctx, fd.revents) < 0 && !r->done) break;
    }
    if (!r->done) {
        smb2_destroy_context(*ctx);
        *ctx = NULL;
        return -EIO;
    }
    if (!r->status) return 0;
    smb2_set_error(*ctx, "%s (0x%08x)", nterror_to_str((uint32_t)r->status), (uint32_t)r->status);
    return -nterror_to_errno((uint32_t)r->status);
}

static int open_node(struct smb2_context **ctx, const char *path, struct smb2fh **file, int directory, int want_delete, int create, uint32_t share_access, int follow) {
    struct reply r = {0};
    struct smb2_create_request req = {0};
    req.impersonation_level = SMB2_IMPERSONATION_IMPERSONATION;
    req.desired_access = SMB2_FILE_READ_DATA | SMB2_FILE_READ_ATTRIBUTES | (want_delete ? SMB2_DELETE : 0) | (create ? SMB2_FILE_WRITE_DATA : 0);
    req.share_access = share_access;
    req.create_disposition = create ? SMB2_FILE_CREATE : SMB2_FILE_OPEN;
    req.create_options = (directory ? SMB2_FILE_DIRECTORY_FILE : SMB2_FILE_NON_DIRECTORY_FILE) | (follow ? 0 : SMB2_FILE_OPEN_REPARSE_POINT);
    req.name = path;
    int rc = exchange(ctx, smb2_cmd_create_async(*ctx, &req, opened, &r), &r);
    if (rc) return rc;
    if ((!follow && (r.attributes & SMB2_FILE_ATTRIBUTE_REPARSE_POINT)) || !!(r.attributes & SMB2_FILE_ATTRIBUTE_DIRECTORY) != !!directory) {
        smb2_destroy_context(*ctx);
        *ctx = NULL;
        return -EACCES;
    }
    *file = smb2_fh_from_file_id(*ctx, &r.id);
    if (!*file) {
        smb2_destroy_context(*ctx);
        *ctx = NULL;
        return -ENOMEM;
    }
    return 0;
}

int smbwebclient_capture_open(struct smb2_context **ctx, const char *path, struct smb2fh **file, int directory, int want_delete) {
    return open_node(ctx, path, file, directory, want_delete, 0, SMB2_FILE_SHARE_READ, 0);
}

int smbwebclient_restore_create(struct smb2_context **ctx, const char *path, struct smb2fh **file, int directory) {
    return open_node(ctx, path, file, directory, 1, 1, SMB2_FILE_SHARE_READ, 0);
}

int smbwebclient_publish_parent(struct smb2_context **ctx, const char *path, struct smb2fh **file) {
    return open_node(ctx, path, file, 1, 0, 0, SMB2_FILE_SHARE_READ | SMB2_FILE_SHARE_WRITE, 0);
}

int smbwebclient_list_open(struct smb2_context **ctx, const char *path, struct smb2fh **file) {
    return open_node(ctx, path, file, 1, 0, 0, SMB2_FILE_SHARE_READ | SMB2_FILE_SHARE_WRITE, 1);
}

int smbwebclient_restore_rename(struct smb2_context **ctx, struct smb2fh *file, const char *path, int *sharing_violation) {
    struct reply r = {0};
    struct smb2_file_rename_info name = { .replace_if_exist = 0, .file_name = (const uint8_t *)path };
    struct smb2_set_info_request req = {0};
    req.info_type = SMB2_0_INFO_FILE;
    req.file_info_class = SMB2_FILE_RENAME_INFORMATION;
    memcpy(req.file_id, *smb2_get_file_id(file), sizeof(req.file_id));
    req.input_data = &name;
    int rc = exchange(ctx, smb2_cmd_set_info_async(*ctx, &req, complete, &r), &r);
    if (sharing_violation) *sharing_violation = r.done && (uint32_t)r.status == SMB2_STATUS_SHARING_VIOLATION;
    return rc;
}

int smbwebclient_supports_reparse(struct smb2_context **ctx, struct smb2fh *file) {
    struct reply r = {0};
    struct smb2_query_info_request req = {0};
    req.info_type = SMB2_0_INFO_FILESYSTEM;
    req.file_info_class = SMB2_FILE_FS_ATTRIBUTE_INFORMATION;
    req.output_buffer_length = 65536;
    memcpy(req.file_id, *smb2_get_file_id(file), sizeof(req.file_id));
    int rc = exchange(ctx, smb2_cmd_query_info_async(*ctx, &req, fs_attributes, &r), &r);
    return rc ? rc : r.supports_reparse;
}

static int query_directory(struct smb2_context **ctx, struct smb2fh *dir, struct reply *r, int restart, int single) {
    struct smb2_query_directory_request req = {0};
    req.file_information_class = SMB2_FILE_ID_FULL_DIRECTORY_INFORMATION;
    req.flags = (single ? SMB2_RETURN_SINGLE_ENTRY : 0) | (restart ? SMB2_RESTART_SCANS : 0);
    memcpy(req.file_id, *smb2_get_file_id(dir), sizeof(req.file_id));
    req.output_buffer_length = 65536;
    req.name = "*";
    int rc = exchange(ctx, smb2_cmd_query_directory_async(*ctx, &req, directory_entry, r), r);
    if (r->invalid_name) return 2;
    if (r->stopped) return 3;
    return (uint32_t)r->status == SMB2_STATUS_NO_MORE_FILES ? 1 : rc;
}

int smbwebclient_capture_next(struct smb2_context **ctx, struct smb2fh *dir, struct capture_dirent *entry, int restart) {
    struct reply r = { .dirent = entry };
    return query_directory(ctx, dir, &r, restart, 1);
}

int smbwebclient_list_batch(struct smb2_context **ctx, struct smb2fh *dir, directory_visit visit, void *opaque, int restart) {
    struct reply r = { .visit = visit, .visitor_data = opaque };
    return query_directory(ctx, dir, &r, restart, 0);
}

int smbwebclient_capture_check_streams(struct smb2_context **ctx, struct smb2fh *file, int directory) {
    struct reply r = { .directory = directory };
    struct smb2_query_info_request req = {0};
    req.info_type = SMB2_0_INFO_FILE;
    req.file_info_class = SMB2_FILE_STREAM_INFORMATION;
    req.output_buffer_length = 65536;
    memcpy(req.file_id, *smb2_get_file_id(file), sizeof(req.file_id));
    int rc = exchange(ctx, smb2_cmd_query_info_async(*ctx, &req, streams_checked, &r), &r);
    return rc ? rc : r.extra_streams;
}

int smbwebclient_capture_delete(struct smb2_context **ctx, struct smb2fh *file, int *rejected) {
    struct reply r = {0};
    struct smb2_file_disposition_info disposition = { .delete_pending = 1 };
    struct smb2_set_info_request req = {0};
    req.info_type = SMB2_0_INFO_FILE;
    req.file_info_class = SMB2_FILE_DISPOSITION_INFORMATION;
    memcpy(req.file_id, *smb2_get_file_id(file), sizeof(req.file_id));
    req.input_data = &disposition;
    int rc = exchange(ctx, smb2_cmd_set_info_async(*ctx, &req, complete, &r), &r);
    *rejected = r.done && ((uint32_t)r.status == SMB2_STATUS_ACCESS_DENIED ||
        (uint32_t)r.status == SMB2_STATUS_CANNOT_DELETE ||
        (uint32_t)r.status == SMB2_STATUS_DIRECTORY_NOT_EMPTY ||
        (uint32_t)r.status == SMB2_STATUS_SHARING_VIOLATION ||
        (uint32_t)r.status == SMB2_STATUS_MEDIA_WRITE_PROTECTED);
    return rc;
}
