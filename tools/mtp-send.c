#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <libgen.h>
#include <libmtp.h>

static off_t get_file_size(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) {
        return -1;
    }
    return st.st_size;
}

int main(int argc, char **argv) {
    if (argc != 4) {
        fprintf(stderr, "Usage: %s <local-file> <parent-id> <storage-id>\n", argv[0]);
        return 1;
    }

    const char *local_file = argv[1];
    char *endptr;
    unsigned long raw_parent = strtoul(argv[2], &endptr, 10);
    if (*endptr != '\0' || argv[2] == endptr) {
        fprintf(stderr, "Error: parent-id must be an integer, got: %s\n", argv[2]);
        return 1;
    }
    uint32_t parent_id = (uint32_t)raw_parent;

    unsigned long raw_storage = strtoul(argv[3], &endptr, 10);
    if (*endptr != '\0' || argv[3] == endptr) {
        fprintf(stderr, "Error: storage-id must be an integer, got: %s\n", argv[3]);
        return 1;
    }
    uint32_t storage_id = (uint32_t)raw_storage;

    off_t file_size = get_file_size(local_file);
    if (file_size < 0) {
        fprintf(stderr, "Error: Cannot stat file '%s'\n", local_file);
        return 1;
    }

    LIBMTP_Init();
    LIBMTP_mtpdevice_t *device = LIBMTP_Get_First_Device();
    if (device == NULL) {
        fprintf(stderr, "Error: No MTP devices found\n");
        return 1;
    }

    char *filename_copy = strdup(local_file);
    if (filename_copy == NULL) {
        fprintf(stderr, "Error: Memory allocation failed\n");
        LIBMTP_Release_Device(device);
        return 1;
    }
    char *filename = basename(filename_copy);
    if (filename == NULL || filename[0] == '\0') {
        fprintf(stderr, "Error: Invalid filename from path '%s'\n", local_file);
        free(filename_copy);
        LIBMTP_Release_Device(device);
        return 1;
    }

    LIBMTP_file_t *file_metadata = LIBMTP_new_file_t();
    if (file_metadata == NULL) {
        fprintf(stderr, "Error: Failed to create file metadata\n");
        LIBMTP_Dump_Errorstack(device);
        LIBMTP_Clear_Errorstack(device);
        free(filename_copy);
        LIBMTP_Release_Device(device);
        return 1;
    }

    file_metadata->filename = strdup(filename);
    if (file_metadata->filename == NULL) {
        fprintf(stderr, "Error: Failed to allocate memory for filename\n");
        LIBMTP_destroy_file_t(file_metadata);
        free(filename_copy);
        LIBMTP_Release_Device(device);
        return 1;
    }
    file_metadata->filesize = (uint64_t)file_size;
    file_metadata->filetype = LIBMTP_FILETYPE_UNKNOWN;
    file_metadata->parent_id = parent_id;
    file_metadata->storage_id = storage_id;

    int result = LIBMTP_Send_File_From_File(device, local_file, file_metadata, NULL, NULL);

    if (result != 0) {
        fprintf(stderr, "Error: Failed to send file to MTP device\n");
        LIBMTP_Dump_Errorstack(device);
        LIBMTP_Clear_Errorstack(device);
        LIBMTP_destroy_file_t(file_metadata);
        free(filename_copy);
        LIBMTP_Release_Device(device);
        return 1;
    }

    LIBMTP_destroy_file_t(file_metadata);
    free(filename_copy);
    LIBMTP_Release_Device(device);
    return 0;
}
