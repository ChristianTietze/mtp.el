## 1. C Helper Tool

- [ ] 1.1 Create tools/mtp-send.c with libmtp API integration
- [ ] 1.2 Implement argument parsing for <local-file> <parent-id> <storage-id>
- [ ] 1.3 Implement MTP device discovery and file metadata creation
- [ ] 1.4 Implement file upload via LIBMTP_Send_File_From_File()
- [ ] 1.5 Add error handling with stderr output for all failure modes

## 2. Build System

- [ ] 2.1 Add tools target to Makefile
- [ ] 2.2 Configure pkg-config integration for libmtp flags
- [ ] 2.3 Test compilation with make tools

## 3. Elisp Integration

- [ ] 3.1 Update mtp-sendfile-program defcustom default to "mtp-send" in mtp.el
- [ ] 3.2 Verify mtp-backend-send-file arg order matches new tool signature
- [ ] 3.3 Review existing error handling in mtp-backend-send-file

## 4. Testing

- [ ] 4.1 Run make all to verify Elisp tests still pass
- [ ] 4.2 Manual integration test: write-region to subdirectory on real device
- [ ] 4.3 Verify cache invalidation after upload

## 5. Documentation

- [ ] 5.1 Update system dependencies documentation to mention libmtp requirement
- [ ] 5.2 Document make tools build step
