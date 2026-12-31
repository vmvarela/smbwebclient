/* Application-side adapter for the public libsmb2 raw file operations. */
#include "config.h"
#include <stdint.h>
#include <string.h>
#include <errno.h>
#include <time.h>
#ifndef _WIN32
#include <poll.h>
#endif
#include "compat.h"
#include "smb2.h"
#include "libsmb2.h"
#include "libsmb2-raw.h"

struct reply {
    int done, status, extra_streams;
    const char *path;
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
        if (!stream || (stream->stream_name_length && !stream->stream_name))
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

static void canonical_name_checked(struct smb2_context *ctx, int status, void *data, void *opaque) {
    struct reply *r = opaque;
    if (!status && data) {
        struct smb2_query_info_reply *rep = data;
        struct smb2_file_name_info *info = rep->output_buffer;
        if (!info || !info->name) {
            status = SMB2_STATUS_UNSUCCESSFUL;
        } else {
            const char *name = (const char *)info->name;
            if (*name == '\\') name++;
            if (strcmp(name, r->path)) status = SMB2_STATUS_ACCESS_DENIED;
        }
        if (info) smb2_free_data(ctx, info);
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
    return r->status ? -nterror_to_errno((uint32_t)r->status) : 0;
}

int smbwebclient_capture_open(struct smb2_context **ctx, const char *path, struct smb2fh **file) {
    struct reply r = {0};
    struct smb2_create_request req = {0};
    req.impersonation_level = SMB2_IMPERSONATION_IMPERSONATION;
    req.desired_access = SMB2_FILE_READ_DATA | SMB2_FILE_READ_ATTRIBUTES | SMB2_DELETE;
    req.share_access = SMB2_FILE_SHARE_READ;
    req.create_disposition = SMB2_FILE_OPEN;
    req.create_options = SMB2_FILE_NON_DIRECTORY_FILE | SMB2_FILE_OPEN_REPARSE_POINT;
    req.name = path;
    int rc = exchange(ctx, smb2_cmd_create_async(*ctx, &req, opened, &r), &r);
    if (rc) return rc;
    if (r.attributes & (SMB2_FILE_ATTRIBUTE_DIRECTORY | SMB2_FILE_ATTRIBUTE_REPARSE_POINT)) {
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

int smbwebclient_capture_check_name(struct smb2_context **ctx, struct smb2fh *file, const char *path) {
    struct reply r = { .path = path };
    struct smb2_query_info_request req = {0};
    req.info_type = SMB2_0_INFO_FILE;
    req.file_info_class = SMB2_FILE_NORMALIZED_NAME_INFORMATION;
    req.output_buffer_length = 65536;
    memcpy(req.file_id, *smb2_get_file_id(file), sizeof(req.file_id));
    return exchange(ctx, smb2_cmd_query_info_async(*ctx, &req, canonical_name_checked, &r), &r);
}

int smbwebclient_capture_check_streams(struct smb2_context **ctx, struct smb2fh *file) {
    struct reply r = {0};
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
        (uint32_t)r.status == SMB2_STATUS_SHARING_VIOLATION ||
        (uint32_t)r.status == SMB2_STATUS_MEDIA_WRITE_PROTECTED);
    return rc;
}
