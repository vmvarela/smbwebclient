#ifdef _WIN32
#include <windows.h>
#include <aclapi.h>
#include <stdio.h>
#include <string.h>

static int trash_error(const char *operation, DWORD error) {
    fprintf(stderr, "local trash: %s failed (Windows error %lu)\n", operation, (unsigned long)error);
    return 0;
}

static HANDLE open_dir_access(HANDLE original, DWORD access) {
    WCHAR path[32768];
    DWORD length = GetFinalPathNameByHandleW(original, path, ARRAYSIZE(path), FILE_NAME_NORMALIZED);
    if (!length || length >= ARRAYSIZE(path)) return INVALID_HANDLE_VALUE;
    HANDLE opened = CreateFileW(path, access, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                                NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (opened == INVALID_HANDLE_VALUE) return opened;
    FILE_ID_INFO before, after;
    if (!GetFileInformationByHandleEx(original, FileIdInfo, &before, sizeof(before)) ||
        !GetFileInformationByHandleEx(opened, FileIdInfo, &after, sizeof(after)) ||
        before.VolumeSerialNumber != after.VolumeSerialNumber ||
        memcmp(&before.FileId, &after.FileId, sizeof(before.FileId)) != 0) {
        CloseHandle(opened);
        SetLastError(ERROR_ACCESS_DENIED);
        return INVALID_HANDLE_VALUE;
    }
    return opened;
}

static int trusted_sid(PSID sid, PSID user) {
    return EqualSid(sid, user) || IsWellKnownSid(sid, WinLocalSystemSid) ||
           IsWellKnownSid(sid, WinBuiltinAdministratorsSid);
}

/* A configured directory is accepted only if its actual ACL is private.
   For a newly created empty directory establish a non-inheriting private ACL. */
int smbwebclient_private_dir(HANDLE dir, int created) {
    union { TOKEN_USER alignment; BYTE bytes[512]; } token_data;
    HANDLE token;
    DWORD size;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return trash_error("open token", GetLastError());
    BOOL ok = GetTokenInformation(token, TokenUser, token_data.bytes, sizeof(token_data), &size);
    DWORD token_error = ok ? ERROR_SUCCESS : GetLastError();
    CloseHandle(token);
    if (!ok) return trash_error("read user SID", token_error);
    PSID user = ((TOKEN_USER *)token_data.bytes)->User.Sid;
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(dir, &info)) return trash_error("read directory attributes", GetLastError());
    if (!(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) ||
        (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) return trash_error("unsafe directory type", ERROR_ACCESS_DENIED);
    PSID owner = NULL;
    PACL acl = NULL;
    PSECURITY_DESCRIPTOR sd = NULL;
    DWORD rc = GetSecurityInfo(dir, SE_FILE_OBJECT, OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION,
                               &owner, NULL, &acl, NULL, &sd);
    if (rc != ERROR_SUCCESS) return trash_error("read owner and ACL", rc);
    int valid = owner && trusted_sid(owner, user);
    LocalFree(sd);
    if (!valid) return trash_error("untrusted directory owner", ERROR_ACCESS_DENIED);
    if (created) {
        BYTE system[SECURITY_MAX_SID_SIZE], admins[SECURITY_MAX_SID_SIZE], acl_buf[512];
        DWORD ss = sizeof(system), as = sizeof(admins);
        if (!CreateWellKnownSid(WinLocalSystemSid, NULL, system, &ss) ||
            !CreateWellKnownSid(WinBuiltinAdministratorsSid, NULL, admins, &as)) return trash_error("create built-in SIDs", GetLastError());
        acl = (PACL)acl_buf;
        if (!InitializeAcl(acl, sizeof(acl_buf), ACL_REVISION)) return trash_error("initialize ACL", GetLastError());
        PSID allowed[] = { user, system, admins };
        for (int i = 0; i < 3; ++i)
            if (!AddAccessAllowedAceEx(acl, ACL_REVISION, OBJECT_INHERIT_ACE | CONTAINER_INHERIT_ACE,
                                       FILE_ALL_ACCESS, allowed[i])) return trash_error("add private ACE", GetLastError());
        HANDLE write = open_dir_access(dir, WRITE_DAC | READ_CONTROL);
        if (write == INVALID_HANDLE_VALUE) return trash_error("reopen directory for ACL", GetLastError());
        rc = SetSecurityInfo(write, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION | PROTECTED_DACL_SECURITY_INFORMATION,
                                   NULL, NULL, acl, NULL);
        CloseHandle(write);
        if (rc != ERROR_SUCCESS) return trash_error("set private ACL", rc);
    }
    sd = NULL;
    rc = GetSecurityInfo(dir, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, NULL, NULL, &acl, NULL, &sd);
    if (rc != ERROR_SUCCESS) return trash_error("read back ACL", rc);
    SECURITY_DESCRIPTOR_CONTROL control;
    DWORD revision;
    valid = acl != NULL && GetSecurityDescriptorControl(sd, &control, &revision) &&
            (control & SE_DACL_PROTECTED);
    if (acl) for (DWORD i = 0; valid && i < acl->AceCount; ++i) {
        ACE_HEADER *ace;
        if (!GetAce(acl, i, (void **)&ace)) { valid = 0; break; }
        if (ace->AceType == ACCESS_ALLOWED_ACE_TYPE) {
            valid = trusted_sid(&((ACCESS_ALLOWED_ACE *)ace)->SidStart, user);
        } else if (ace->AceType != ACCESS_DENIED_ACE_TYPE) {
            valid = 0;
        }
    }
    LocalFree(sd);
    return valid ? 1 : trash_error("verify protected ACL", ERROR_ACCESS_DENIED);
}
int smbwebclient_sync_dir(HANDLE dir) {
    HANDLE write = open_dir_access(dir, GENERIC_WRITE);
    if (write == INVALID_HANDLE_VALUE) return trash_error("reopen directory for flush", GetLastError());
    BOOL ok = FlushFileBuffers(write);
    DWORD error = ok ? ERROR_SUCCESS : GetLastError();
    CloseHandle(write);
    return ok ? 1 : trash_error("flush directory", error);
}

#else
#include <sys/stat.h>
#include <unistd.h>
int smbwebclient_private_dir(int dir, int created) {
    (void)created;
    struct stat st;
    return fstat(dir, &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == geteuid() && (st.st_mode & 077) == 0;
}
#endif
