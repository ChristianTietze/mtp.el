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
    uint32_t parent_id = (uint32_t)atoi(argv[2]);
    uint32_t storage_id = (uint32_t)atoi(argv[3]);

    off_t file_size = get_file_size(local_file);
    if (file_size < 0) {
        fprintf(stderr, "Error: Cannot stat file '%s'\n", local_file);
        return 1;
    }

    LIBMTP_Init();
    LIBMTP_mtpdevice_t *device = LIBMTP_Get_First_Device();
    if (device == NULL) {
        fprintf(stderr, "Error: No MTP devices found\n");
        LIBMTP_Dump_Errorstack(device);
        LIBMTP_Clear_Errorstack(device);
        return 1;
    }

    char *filename_copy = strdup(local_file);
    if (filename_copy == NULL) {
        fprintf(stderr, "Error: Memory allocation failed\n");
        LIBMTP_Release_Device(device);
        return 1;
    }
    char *filename = basename(filename_copy);

    LIBMTP_file_t *file_metadata = LIBMTP_new_file_t();
    if (file_metadata == NULL) {
        fprintf(stderr, "Error: Failed to create file metadata\n");
        free(filename_copy);
        LIBMTP_Release_Device(device);
        return 1;
    }

    file_metadata->filename = strdup(filename);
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
