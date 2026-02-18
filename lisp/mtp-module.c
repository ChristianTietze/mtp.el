#define _POSIX_C_SOURCE 200809L
#include <emacs-module.h>
#include <libmtp.h>
#include <string.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <assert.h>

int plugin_is_GPL_compatible;

typedef struct {
  LIBMTP_mtpdevice_t *device;
  int is_null;
} mtp_device_handle;

static void
finalize_device_handle(void *ptr)
{
  mtp_device_handle *handle = (mtp_device_handle *)ptr;
  if (handle && !handle->is_null && handle->device) {
    LIBMTP_Release_Device(handle->device);
    handle->device = NULL;
    handle->is_null = 1;
  }
  free(handle);
}

static void
signal_file_error(emacs_env *env, const char *msg)
{
  emacs_value signal_symbol = env->intern(env, "file-error");
  emacs_value error_string = env->make_string(env, msg, strlen(msg));
  emacs_value list_fn = env->intern(env, "list");
  emacs_value signal_data = env->funcall(env, list_fn, 1, &error_string);
  env->non_local_exit_signal(env, signal_symbol, signal_data);
}

static emacs_value
make_file_plist(emacs_env *env, LIBMTP_file_t *file)
{
  emacs_value plist_args[14];
  emacs_value list_func = env->intern(env, "list");

  plist_args[0] = env->intern(env, ":id");
  plist_args[1] = env->make_integer(env, file->item_id);

  plist_args[2] = env->intern(env, ":name");
  const char *name = file->filename ? file->filename : "";
  plist_args[3] = env->make_string(env, name, strlen(name));

  plist_args[4] = env->intern(env, ":size");
  plist_args[5] = env->make_integer(env, file->filesize);

  plist_args[6] = env->intern(env, ":type");
  plist_args[7] = (file->filetype == LIBMTP_FILETYPE_FOLDER) ?
                  env->intern(env, "dir") : env->intern(env, "file");

  plist_args[8] = env->intern(env, ":parent-id");
  plist_args[9] = env->make_integer(env, file->parent_id);

  plist_args[10] = env->intern(env, ":storage-id");
  plist_args[11] = env->make_integer(env, file->storage_id);

  plist_args[12] = env->intern(env, ":mtime");
  plist_args[13] = env->make_integer(env, file->modificationdate);

  return env->funcall(env, list_func, 14, plist_args);
}

static emacs_value
make_folder_plist(emacs_env *env, LIBMTP_folder_t *folder)
{
  emacs_value plist_args[14];
  emacs_value list_func = env->intern(env, "list");

  plist_args[0] = env->intern(env, ":id");
  plist_args[1] = env->make_integer(env, folder->folder_id);

  plist_args[2] = env->intern(env, ":name");
  const char *name = folder->name ? folder->name : "";
  plist_args[3] = env->make_string(env, name, strlen(name));

  plist_args[4] = env->intern(env, ":size");
  plist_args[5] = env->make_integer(env, 0);

  plist_args[6] = env->intern(env, ":type");
  plist_args[7] = env->intern(env, "dir");

  plist_args[8] = env->intern(env, ":parent-id");
  plist_args[9] = env->make_integer(env, folder->parent_id);

  plist_args[10] = env->intern(env, ":storage-id");
  plist_args[11] = env->make_integer(env, folder->storage_id);

  plist_args[12] = env->intern(env, ":mtime");
  plist_args[13] = env->make_integer(env, 0);

  return env->funcall(env, list_func, 14, plist_args);
}

static void
destroy_file_list(LIBMTP_file_t *files)
{
  LIBMTP_file_t *current = files;
  while (current) {
    LIBMTP_file_t *next = current->next;
    LIBMTP_destroy_file_t(current);
    current = next;
  }
}

static int
collect_child_folder_plists(emacs_env *env, LIBMTP_folder_t *folder, uint32_t parent_id,
                            emacs_value **result, size_t *result_cnt, size_t *result_cap,
                            uint32_t **synth_ids, size_t *synth_cnt, size_t *synth_cap)
{
  if (!folder) return 1;

  if (folder->parent_id == parent_id) {
    if (*result_cnt >= *result_cap) {
      size_t new_cap = (*result_cap) * 2;
      emacs_value *new_result = realloc(*result, new_cap * sizeof(emacs_value));
      if (!new_result) return 0;
      *result = new_result;
      *result_cap = new_cap;
    }
    (*result)[(*result_cnt)++] = make_folder_plist(env, folder);

    if (*synth_cnt >= *synth_cap) {
      size_t new_cap = (*synth_cap) * 2;
      uint32_t *new_synth_ids = realloc(*synth_ids, new_cap * sizeof(uint32_t));
      if (!new_synth_ids) return 0;
      *synth_ids = new_synth_ids;
      *synth_cap = new_cap;
    }
    (*synth_ids)[(*synth_cnt)++] = folder->folder_id;
  }

  if (!collect_child_folder_plists(env, folder->child, parent_id,
                                   result, result_cnt, result_cap,
                                   synth_ids, synth_cnt, synth_cap)) {
    return 0;
  }
  if (!collect_child_folder_plists(env, folder->sibling, parent_id,
                                   result, result_cnt, result_cap,
                                   synth_ids, synth_cnt, synth_cap)) {
    return 0;
  }
  return 1;
}

static mtp_device_handle*
validate_alive_handle(emacs_env *env, emacs_value handle_arg)
{
  mtp_device_handle *handle = env->get_user_ptr(env, handle_arg);
  if (!handle || handle->is_null || !handle->device) {
    signal_file_error(env, "Device handle is not alive");
    return NULL;
  }
  return handle;
}

static LIBMTP_folder_t*
find_folder_by_id(LIBMTP_folder_t *folder, uint32_t target_id)
{
  if (!folder) return NULL;

  if (folder->folder_id == target_id) {
    return folder;
  }

  LIBMTP_folder_t *found = find_folder_by_id(folder->child, target_id);
  if (found) return found;

  return find_folder_by_id(folder->sibling, target_id);
}

static int
collect_folder_ids(LIBMTP_folder_t *folder, uint32_t **ids, size_t *count, size_t *capacity)
{
  if (!folder) return 1;

  if (*count >= *capacity) {
    size_t new_cap = (*capacity) * 2;
    uint32_t *new_ids = realloc(*ids, new_cap * sizeof(uint32_t));
    if (!new_ids) return 0;
    *ids = new_ids;
    *capacity = new_cap;
  }
  (*ids)[(*count)++] = folder->folder_id;

  if (!collect_folder_ids(folder->child, ids, count, capacity)) return 0;
  if (!collect_folder_ids(folder->sibling, ids, count, capacity)) return 0;
  return 1;
}

static int
id_in_set(uint32_t id, uint32_t *ids, size_t count)
{
  for (size_t i = 0; i < count; i++) {
    if (ids[i] == id) return 1;
  }
  return 0;
}

static void
signal_mtp_error(emacs_env *env, LIBMTP_mtpdevice_t *device, const char *context, uint32_t id)
{
  char error_msg[1024];
  int offset = 0;

  offset += snprintf(error_msg + offset, sizeof(error_msg) - offset, "%s (ID %u)", context, id);

  LIBMTP_error_t *errstack = LIBMTP_Get_Errorstack(device);
  if (errstack && offset < (int)sizeof(error_msg) - 1) {
    offset += snprintf(error_msg + offset, sizeof(error_msg) - offset, ": %s", errstack->error_text);
  }

  signal_file_error(env, error_msg);

  LIBMTP_Clear_Errorstack(device);
}

static emacs_value
Fmtp_module_init(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)nargs;
  (void)args;
  (void)data;

  LIBMTP_Init();
  return env->intern(env, "t");
}

static emacs_value
Fmtp_module_version(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)nargs;
  (void)args;
  (void)data;

  const char *version = LIBMTP_VERSION_STRING;
  return env->make_string(env, version, strlen(version));
}

static emacs_value
Fmtp_module_backend_info(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)nargs;
  (void)args;
  (void)data;

  const char *version = LIBMTP_VERSION_STRING;
  emacs_value plist_args[4];
  plist_args[0] = env->intern(env, ":libmtp-version");
  plist_args[1] = env->make_string(env, version, strlen(version));
  plist_args[2] = env->intern(env, ":module-api-version");
  plist_args[3] = env->make_integer(env, 1);

  emacs_value list_func = env->intern(env, "list");
  return env->funcall(env, list_func, 4, plist_args);
}

static emacs_value
Fmtp_module_detect(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)nargs;
  (void)args;
  (void)data;

  LIBMTP_raw_device_t *raw_devices = NULL;
  int numdevs = 0;
  LIBMTP_error_number_t err = LIBMTP_Detect_Raw_Devices(&raw_devices, &numdevs);

  if (err != LIBMTP_ERROR_NONE || numdevs == 0) {
    free(raw_devices);
    return env->intern(env, "nil");
  }

  emacs_value list_func = env->intern(env, "list");
  emacs_value *device_plists = malloc(numdevs * sizeof(emacs_value));
  if (!device_plists) {
    free(raw_devices);
    signal_file_error(env, "Memory allocation failed during detect");
    return env->intern(env, "nil");
  }
  int actual_count = 0;

  for (int i = 0; i < numdevs; i++) {
    LIBMTP_raw_device_t *raw = &raw_devices[i];
    emacs_value plist_args[22];

    const char *mfr = raw->device_entry.vendor ? raw->device_entry.vendor : "Unknown";
    const char *mdl = raw->device_entry.product ? raw->device_entry.product : "Unknown";
    const char *ser = "0";
    char *mfr_str = NULL;
    char *mdl_str = NULL;
    char *serial_str = NULL;
    uint32_t storage_id = 0;
    uint64_t storage_total = 0;
    uint64_t storage_free = 0;
    LIBMTP_mtpdevice_t *temp_device = LIBMTP_Open_Raw_Device_Uncached(raw);
    if (!temp_device) {
      continue;
    }
    mfr_str = LIBMTP_Get_Manufacturername(temp_device);
    if (mfr_str && mfr_str[0])
      mfr = mfr_str;
    mdl_str = LIBMTP_Get_Modelname(temp_device);
    if (mdl_str && mdl_str[0])
      mdl = mdl_str;
    serial_str = LIBMTP_Get_Serialnumber(temp_device);
    if (serial_str)
      ser = serial_str;
    if (LIBMTP_Get_Storage(temp_device, 0) == 0 && temp_device->storage) {
      storage_id = temp_device->storage->id;
      storage_total = temp_device->storage->MaxCapacity;
      storage_free = temp_device->storage->FreeSpaceInBytes;
    }
    LIBMTP_Release_Device(temp_device);

    char name_buf[512];
    strncpy(name_buf, mdl, sizeof(name_buf) - 1);
    name_buf[sizeof(name_buf) - 1] = '\0';
    for (char *p = name_buf; *p; p++) {
      if (*p == ' ') *p = '_';
    }

    plist_args[0] = env->intern(env, ":manufacturer");
    plist_args[1] = env->make_string(env, mfr, strlen(mfr));

    plist_args[2] = env->intern(env, ":model");
    plist_args[3] = env->make_string(env, mdl, strlen(mdl));

    plist_args[4] = env->intern(env, ":name");
    plist_args[5] = env->make_string(env, name_buf, strlen(name_buf));

    plist_args[6] = env->intern(env, ":serial");
    plist_args[7] = env->make_string(env, ser, strlen(ser));
    free(mfr_str);
    free(mdl_str);
    free(serial_str);

    plist_args[8] = env->intern(env, ":bus");
    plist_args[9] = env->make_integer(env, raw->bus_location);

    plist_args[10] = env->intern(env, ":devnum");
    plist_args[11] = env->make_integer(env, raw->devnum);

    plist_args[12] = env->intern(env, ":storage-id");
    plist_args[13] = env->make_integer(env, storage_id);

    plist_args[14] = env->intern(env, ":storage-total");
    plist_args[15] = env->make_integer(env, storage_total);

    plist_args[16] = env->intern(env, ":storage-free");
    plist_args[17] = env->make_integer(env, storage_free);

    plist_args[18] = env->intern(env, ":vendor-id");
    plist_args[19] = env->make_integer(env, raw->device_entry.vendor_id);

    plist_args[20] = env->intern(env, ":product-id");
    plist_args[21] = env->make_integer(env, raw->device_entry.product_id);

    device_plists[actual_count] = env->funcall(env, list_func, 22, plist_args);
    actual_count++;
  }

  emacs_value result = env->funcall(env, list_func, actual_count, device_plists);

  free(device_plists);
  free(raw_devices);

  return result;
}

static emacs_value
Fmtp_module_open(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;

  if (nargs != 2) {
    emacs_value signal_symbol = env->intern(env, "wrong-number-of-arguments");
    emacs_value signal_data = env->make_integer(env, nargs);
    env->non_local_exit_signal(env, signal_symbol, signal_data);
    return env->intern(env, "nil");
  }

  int bus = env->extract_integer(env, args[0]);
  int devnum = env->extract_integer(env, args[1]);

  LIBMTP_raw_device_t *raw_devices = NULL;
  int numdevs = 0;
  LIBMTP_error_number_t err = LIBMTP_Detect_Raw_Devices(&raw_devices, &numdevs);

  if (err != LIBMTP_ERROR_NONE || numdevs == 0) {
    free(raw_devices);
    char error_msg[256];
    snprintf(error_msg, sizeof(error_msg), "No MTP devices found (bus %d, devnum %d)", bus, devnum);
    signal_file_error(env, error_msg);
    return env->intern(env, "nil");
  }

  LIBMTP_raw_device_t *target_device = NULL;
  for (int i = 0; i < numdevs; i++) {
    if (raw_devices[i].bus_location == (uint32_t)bus && raw_devices[i].devnum == (uint8_t)devnum) {
      target_device = &raw_devices[i];
      break;
    }
  }

  if (!target_device) {
    free(raw_devices);
    char error_msg[256];
    snprintf(error_msg, sizeof(error_msg), "Device not found at bus %d, devnum %d", bus, devnum);
    signal_file_error(env, error_msg);
    return env->intern(env, "nil");
  }

  LIBMTP_mtpdevice_t *device = LIBMTP_Open_Raw_Device_Uncached(target_device);
  free(raw_devices);

  if (!device) {
    char error_msg[256];
    snprintf(error_msg, sizeof(error_msg), "Failed to open device at bus %d, devnum %d", bus, devnum);
    signal_file_error(env, error_msg);
    return env->intern(env, "nil");
  }

  mtp_device_handle *handle = malloc(sizeof(mtp_device_handle));
  if (!handle) {
    LIBMTP_Release_Device(device);
    signal_file_error(env, "Memory allocation failed for device handle");
    return env->intern(env, "nil");
  }
  handle->device = device;
  handle->is_null = 0;

  return env->make_user_ptr(env, finalize_device_handle, handle);
}

static emacs_value
Fmtp_module_close(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;

  if (nargs != 1) {
    emacs_value signal_symbol = env->intern(env, "wrong-number-of-arguments");
    emacs_value signal_data = env->make_integer(env, nargs);
    env->non_local_exit_signal(env, signal_symbol, signal_data);
    return env->intern(env, "nil");
  }

  mtp_device_handle *handle = env->get_user_ptr(env, args[0]);
  if (!handle) {
    return env->intern(env, "t");
  }

  if (!handle->is_null && handle->device) {
    LIBMTP_Release_Device(handle->device);
    handle->device = NULL;
    handle->is_null = 1;
  }

  return env->intern(env, "t");
}

static emacs_value
Fmtp_module_handle_alive_p(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;

  if (nargs != 1) {
    emacs_value signal_symbol = env->intern(env, "wrong-number-of-arguments");
    emacs_value signal_data = env->make_integer(env, nargs);
    env->non_local_exit_signal(env, signal_symbol, signal_data);
    return env->intern(env, "nil");
  }

  mtp_device_handle *handle = env->get_user_ptr(env, args[0]);
  if (!handle || handle->is_null || !handle->device) {
    return env->intern(env, "nil");
  }

  return env->intern(env, "t");
}

static emacs_value
Fmtp_module_storage_info(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;

  if (nargs != 1) {
    emacs_value signal_symbol = env->intern(env, "wrong-number-of-arguments");
    emacs_value signal_data = env->make_integer(env, nargs);
    env->non_local_exit_signal(env, signal_symbol, signal_data);
    return env->intern(env, "nil");
  }

  mtp_device_handle *handle = env->get_user_ptr(env, args[0]);
  if (!handle || handle->is_null || !handle->device) {
    signal_file_error(env, "Device handle is not alive");
    return env->intern(env, "nil");
  }

  LIBMTP_devicestorage_t *storage = handle->device->storage;
  if (!storage) {
    return env->intern(env, "nil");
  }

  emacs_value list_func = env->intern(env, "list");
  int storage_count = 0;
  LIBMTP_devicestorage_t *s = storage;
  while (s) {
    storage_count++;
    s = s->next;
  }

  emacs_value *storage_plists = malloc(storage_count * sizeof(emacs_value));
  if (!storage_plists) {
    signal_file_error(env, "Memory allocation failed for storage info");
    return env->intern(env, "nil");
  }
  int idx = 0;
  s = storage;
  while (s) {
    emacs_value plist_args[8];

    plist_args[0] = env->intern(env, ":id");
    plist_args[1] = env->make_integer(env, s->id);

    plist_args[2] = env->intern(env, ":description");
    const char *desc = s->StorageDescription ? s->StorageDescription : "";
    plist_args[3] = env->make_string(env, desc, strlen(desc));

    plist_args[4] = env->intern(env, ":capacity");
    plist_args[5] = env->make_integer(env, s->MaxCapacity);

    plist_args[6] = env->intern(env, ":free-space");
    plist_args[7] = env->make_integer(env, s->FreeSpaceInBytes);

    storage_plists[idx++] = env->funcall(env, list_func, 8, plist_args);
    s = s->next;
  }

  emacs_value result = env->funcall(env, list_func, storage_count, storage_plists);
  free(storage_plists);

  return result;
}

static emacs_value
Fmtp_module_debug_level(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;

  if (nargs != 1) {
    emacs_value signal_symbol = env->intern(env, "wrong-number-of-arguments");
    emacs_value signal_data = env->make_integer(env, nargs);
    env->non_local_exit_signal(env, signal_symbol, signal_data);
    return env->intern(env, "nil");
  }

  int level = env->extract_integer(env, args[0]);
  LIBMTP_Set_Debug(level);

  return env->intern(env, "t");
}

static emacs_value
Fmtp_module_list_dir(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t storage_id = (uint32_t)env->extract_integer(env, args[1]);
  uint32_t parent_id = (uint32_t)env->extract_integer(env, args[2]);

  LIBMTP_file_t *files = LIBMTP_Get_Files_And_Folders(handle->device, storage_id, parent_id);

  LIBMTP_folder_t *all_folders = LIBMTP_Get_Folder_List(handle->device);
  size_t fid_cap = 64, fid_cnt = 0;
  uint32_t *fids = NULL;

  size_t capacity = 64;
  size_t count = 0;
  emacs_value *result_array = malloc(capacity * sizeof(emacs_value));
  if (!result_array) {
    LIBMTP_destroy_folder_t(all_folders);
    destroy_file_list(files);
    signal_file_error(env, "Memory allocation failed during list-dir");
    return env->intern(env, "nil");
  }

  size_t synth_cap = 16, synth_cnt = 0;
  uint32_t *synth_ids = NULL;

  if (all_folders) {
    fids = malloc(fid_cap * sizeof(uint32_t));
    if (!fids) {
      LIBMTP_destroy_folder_t(all_folders);
      destroy_file_list(files);
      free(result_array);
      signal_file_error(env, "Memory allocation failed during list-dir");
      return env->intern(env, "nil");
    }
    if (!collect_folder_ids(all_folders, &fids, &fid_cnt, &fid_cap)) {
      LIBMTP_destroy_folder_t(all_folders);
      destroy_file_list(files);
      free(result_array);
      free(fids);
      signal_file_error(env, "Memory allocation failed during list-dir");
      return env->intern(env, "nil");
    }

    synth_ids = malloc(synth_cap * sizeof(uint32_t));
    if (!synth_ids) {
      LIBMTP_destroy_folder_t(all_folders);
      destroy_file_list(files);
      free(result_array);
      free(fids);
      signal_file_error(env, "Memory allocation failed during list-dir");
      return env->intern(env, "nil");
    }
    if (!collect_child_folder_plists(env, all_folders, parent_id,
                                     &result_array, &count, &capacity,
                                     &synth_ids, &synth_cnt, &synth_cap)) {
      LIBMTP_destroy_folder_t(all_folders);
      destroy_file_list(files);
      free(result_array);
      free(fids);
      free(synth_ids);
      signal_file_error(env, "Memory allocation failed during list-dir");
      return env->intern(env, "nil");
    }
    LIBMTP_destroy_folder_t(all_folders);
  }

  LIBMTP_file_t *current = files;
  while (current) {
    if (current->parent_id != parent_id
        || (synth_ids && id_in_set(current->item_id, synth_ids, synth_cnt))) {
      LIBMTP_file_t *next = current->next;
      LIBMTP_destroy_file_t(current);
      current = next;
      continue;
    }

    if (count >= capacity) {
      capacity *= 2;
      emacs_value *new_array = realloc(result_array, capacity * sizeof(emacs_value));
      if (!new_array) {
        free(result_array);
        free(fids);
        free(synth_ids);
        destroy_file_list(current);
        signal_file_error(env, "Memory allocation failed during list-dir");
        return env->intern(env, "nil");
      }
      result_array = new_array;
    }

    if (fids && current->filetype != LIBMTP_FILETYPE_FOLDER
        && id_in_set(current->item_id, fids, fid_cnt)) {
      current->filetype = LIBMTP_FILETYPE_FOLDER;
    }

    emacs_value plist = make_file_plist(env, current);
    if (env->non_local_exit_check(env) != emacs_funcall_exit_return) {
      free(result_array);
      free(fids);
      free(synth_ids);
      destroy_file_list(current);
      return env->intern(env, "nil");
    }

    result_array[count++] = plist;

    LIBMTP_file_t *next = current->next;
    LIBMTP_destroy_file_t(current);
    current = next;
  }

  free(fids);
  free(synth_ids);
  emacs_value list_func = env->intern(env, "list");
  emacs_value result = env->funcall(env, list_func, count, result_array);
  free(result_array);

  return result;
}

static emacs_value
Fmtp_module_get_metadata(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t object_id = (uint32_t)env->extract_integer(env, args[1]);

  LIBMTP_file_t *file = LIBMTP_Get_Filemetadata(handle->device, object_id);

  if (!file) {
    char error_msg[256];
    snprintf(error_msg, sizeof(error_msg), "Object not found: %u", object_id);
    signal_file_error(env, error_msg);
    return env->intern(env, "nil");
  }

  emacs_value result = make_file_plist(env, file);

  LIBMTP_destroy_file_t(file);

  return result;
}

static emacs_value
Fmtp_module_resolve_path(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t storage_id = (uint32_t)env->extract_integer(env, args[1]);

  ptrdiff_t path_size = 0;
  env->copy_string_contents(env, args[2], NULL, &path_size);
  char *path = malloc(path_size);
  if (!path) {
    signal_file_error(env, "Memory allocation failed for path");
    return env->intern(env, "nil");
  }
  env->copy_string_contents(env, args[2], path, &path_size);

  assert(path[0] == '/');

  if (strcmp(path, "/") == 0) {
    free(path);
    return env->intern(env, "nil");
  }

  char *path_copy = strdup(path);
  free(path);
  if (!path_copy) {
    signal_file_error(env, "Memory allocation failed for path");
    return env->intern(env, "nil");
  }

  char *saveptr = NULL;
  char *component = strtok_r(path_copy, "/", &saveptr);
  uint32_t current_parent = 0;

  while (component) {
    LIBMTP_file_t *files = LIBMTP_Get_Files_And_Folders(handle->device, storage_id, current_parent);

    int found = 0;
    LIBMTP_file_t *current = files;
    LIBMTP_file_t *match = NULL;

    while (current) {
      if (current->filename && strcmp(current->filename, component) == 0) {
        found = 1;
        match = current;
        break;
      }
      current = current->next;
    }

    if (!found) {
      current = files;
      while (current) {
        LIBMTP_file_t *next = current->next;
        LIBMTP_destroy_file_t(current);
        current = next;
      }
      free(path_copy);
      return env->intern(env, "nil");
    }

    char *next_component = strtok_r(NULL, "/", &saveptr);
    if (!next_component) {
      emacs_value result = make_file_plist(env, match);

      current = files;
      while (current) {
        LIBMTP_file_t *next = current->next;
        LIBMTP_destroy_file_t(current);
        current = next;
      }
      free(path_copy);
      return result;
    }

    current_parent = match->item_id;

    current = files;
    while (current) {
      LIBMTP_file_t *next = current->next;
      LIBMTP_destroy_file_t(current);
      current = next;
    }

    component = next_component;
  }

  free(path_copy);
  return env->intern(env, "nil");
}

static emacs_value
Fmtp_module_get_file(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t object_id = (uint32_t)env->extract_integer(env, args[1]);

  ptrdiff_t path_size = 0;
  env->copy_string_contents(env, args[2], NULL, &path_size);
  char *local_path = malloc(path_size);
  if (!local_path) {
    signal_file_error(env, "Memory allocation failed for local path");
    return env->intern(env, "nil");
  }
  env->copy_string_contents(env, args[2], local_path, &path_size);

  int ret = LIBMTP_Get_File_To_File(handle->device, object_id, local_path, NULL, NULL);

  if (ret != 0) {
    signal_mtp_error(env, handle->device, "Failed to get file", object_id);
    free(local_path);
    return env->intern(env, "nil");
  }

  emacs_value result = env->make_string(env, local_path, strlen(local_path));
  free(local_path);

  return result;
}

static emacs_value
Fmtp_module_send_file(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  ptrdiff_t local_path_size = 0;
  env->copy_string_contents(env, args[1], NULL, &local_path_size);
  char *local_path = malloc(local_path_size);
  if (!local_path) {
    signal_file_error(env, "Memory allocation failed for local path");
    return env->intern(env, "nil");
  }
  env->copy_string_contents(env, args[1], local_path, &local_path_size);

  uint32_t parent_id = (uint32_t)env->extract_integer(env, args[2]);
  uint32_t storage_id = (uint32_t)env->extract_integer(env, args[3]);

  ptrdiff_t filename_size = 0;
  env->copy_string_contents(env, args[4], NULL, &filename_size);
  char *filename = malloc(filename_size);
  if (!filename) {
    free(local_path);
    signal_file_error(env, "Memory allocation failed for filename");
    return env->intern(env, "nil");
  }
  env->copy_string_contents(env, args[4], filename, &filename_size);

  struct stat st;
  if (stat(local_path, &st) != 0) {
    char error_msg[512];
    snprintf(error_msg, sizeof(error_msg), "Cannot stat local file: %s", local_path);
    signal_file_error(env, error_msg);
    free(local_path);
    free(filename);
    return env->intern(env, "nil");
  }

  LIBMTP_file_t *file_metadata = LIBMTP_new_file_t();
  if (!file_metadata) {
    free(local_path);
    free(filename);
    signal_file_error(env, "Memory allocation failed for file metadata");
    return env->intern(env, "nil");
  }
  file_metadata->filename = strdup(filename);
  if (!file_metadata->filename) {
    LIBMTP_destroy_file_t(file_metadata);
    free(local_path);
    free(filename);
    signal_file_error(env, "Memory allocation failed for file metadata");
    return env->intern(env, "nil");
  }
  file_metadata->filesize = st.st_size;
  file_metadata->filetype = LIBMTP_FILETYPE_UNKNOWN;
  file_metadata->parent_id = parent_id;
  file_metadata->storage_id = storage_id;

  int ret = LIBMTP_Send_File_From_File(handle->device, local_path, file_metadata, NULL, NULL);

  if (ret != 0) {
    signal_mtp_error(env, handle->device, "Failed to send file", parent_id);
    LIBMTP_destroy_file_t(file_metadata);
    free(local_path);
    free(filename);
    return env->intern(env, "nil");
  }

  emacs_value result = env->make_integer(env, file_metadata->item_id);

  LIBMTP_destroy_file_t(file_metadata);
  free(local_path);
  free(filename);

  return result;
}

static emacs_value
Fmtp_module_delete(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t object_id = (uint32_t)env->extract_integer(env, args[1]);

  int ret = LIBMTP_Delete_Object(handle->device, object_id);

  if (ret != 0) {
    signal_mtp_error(env, handle->device, "Failed to delete object", object_id);
    return env->intern(env, "nil");
  }

  return env->intern(env, "t");
}

static emacs_value
Fmtp_module_mkdir(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  ptrdiff_t name_size = 0;
  env->copy_string_contents(env, args[1], NULL, &name_size);
  char *name = malloc(name_size);
  if (!name) {
    signal_file_error(env, "Memory allocation failed for folder name");
    return env->intern(env, "nil");
  }
  env->copy_string_contents(env, args[1], name, &name_size);

  char *name_copy = strdup(name);
  free(name);

  if (!name_copy) {
    signal_file_error(env, "Memory allocation failed for folder name");
    return env->intern(env, "nil");
  }

  uint32_t parent_id = (uint32_t)env->extract_integer(env, args[2]);
  uint32_t storage_id = (uint32_t)env->extract_integer(env, args[3]);

  uint32_t new_id = LIBMTP_Create_Folder(handle->device, name_copy, parent_id, storage_id);
  free(name_copy);

  if (new_id == 0) {
    signal_mtp_error(env, handle->device, "Failed to create folder", parent_id);
    return env->intern(env, "nil");
  }

  return env->make_integer(env, new_id);
}

static emacs_value
Fmtp_module_move(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t object_id = (uint32_t)env->extract_integer(env, args[1]);
  uint32_t storage_id = (uint32_t)env->extract_integer(env, args[2]);
  uint32_t new_parent_id = (uint32_t)env->extract_integer(env, args[3]);

  int ret = LIBMTP_Move_Object(handle->device, object_id, storage_id, new_parent_id);

  if (ret != 0) {
    char error_msg[1024];
    int offset = 0;

    offset += snprintf(error_msg + offset, sizeof(error_msg) - offset, "MoveObject failed (ID %u)", object_id);

    LIBMTP_error_t *errstack = LIBMTP_Get_Errorstack(handle->device);
    if (errstack && offset < (int)sizeof(error_msg) - 1) {
      offset += snprintf(error_msg + offset, sizeof(error_msg) - offset, ": %s", errstack->error_text);
    }

    signal_file_error(env, error_msg);

    LIBMTP_Clear_Errorstack(handle->device);
    return env->intern(env, "nil");
  }

  return env->intern(env, "t");
}

static emacs_value
Fmtp_module_folder_ids(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  LIBMTP_folder_t *folders = LIBMTP_Get_Folder_List(handle->device);
  if (!folders) {
    return env->intern(env, "nil");
  }

  size_t capacity = 64;
  size_t count = 0;
  uint32_t *ids = malloc(capacity * sizeof(uint32_t));
  if (!ids) {
    LIBMTP_destroy_folder_t(folders);
    signal_file_error(env, "Memory allocation failed for folder IDs");
    return env->intern(env, "nil");
  }

  if (!collect_folder_ids(folders, &ids, &count, &capacity)) {
    LIBMTP_destroy_folder_t(folders);
    free(ids);
    signal_file_error(env, "Memory allocation failed for folder IDs");
    return env->intern(env, "nil");
  }
  LIBMTP_destroy_folder_t(folders);

  if (count == 0) {
    free(ids);
    return env->intern(env, "nil");
  }

  emacs_value *vals = malloc(count * sizeof(emacs_value));
  if (!vals) {
    free(ids);
    signal_file_error(env, "Memory allocation failed for folder IDs");
    return env->intern(env, "nil");
  }
  for (size_t i = 0; i < count; i++) {
    vals[i] = env->make_integer(env, ids[i]);
  }

  emacs_value list_func = env->intern(env, "list");
  emacs_value result = env->funcall(env, list_func, count, vals);

  free(ids);
  free(vals);
  return result;
}

static emacs_value
Fmtp_module_rename(emacs_env *env, ptrdiff_t nargs, emacs_value args[], void *data)
{
  (void)data;
  (void)nargs;

  mtp_device_handle *handle = validate_alive_handle(env, args[0]);
  if (!handle) {
    return env->intern(env, "nil");
  }

  uint32_t object_id = (uint32_t)env->extract_integer(env, args[1]);

  ptrdiff_t name_size = 0;
  env->copy_string_contents(env, args[2], NULL, &name_size);
  char *new_name = malloc(name_size);
  if (!new_name) {
    signal_file_error(env, "Memory allocation failed for name");
    return env->intern(env, "nil");
  }
  env->copy_string_contents(env, args[2], new_name, &name_size);

  emacs_value is_dir_val = args[3];
  emacs_value nil_sym = env->intern(env, "nil");
  int is_dir = !env->eq(env, is_dir_val, nil_sym);

  int ret = -1;

  if (is_dir) {
    LIBMTP_folder_t *folders = LIBMTP_Get_Folder_List(handle->device);

    if (!folders) {
      char error_msg[256];
      snprintf(error_msg, sizeof(error_msg), "Failed to get folder list for rename of folder %u", object_id);
      signal_file_error(env, error_msg);
      free(new_name);
      return env->intern(env, "nil");
    }

    LIBMTP_folder_t *target_folder = find_folder_by_id(folders, object_id);

    if (!target_folder) {
      char error_msg[256];
      snprintf(error_msg, sizeof(error_msg), "Folder not found: %u", object_id);
      signal_file_error(env, error_msg);
      LIBMTP_destroy_folder_t(folders);
      free(new_name);
      return env->intern(env, "nil");
    }

    ret = LIBMTP_Set_Folder_Name(handle->device, target_folder, new_name);

    LIBMTP_destroy_folder_t(folders);
  } else {
    LIBMTP_file_t *file = LIBMTP_Get_Filemetadata(handle->device, object_id);

    if (!file) {
      char error_msg[256];
      snprintf(error_msg, sizeof(error_msg), "File not found: %u", object_id);
      signal_file_error(env, error_msg);
      free(new_name);
      return env->intern(env, "nil");
    }

    ret = LIBMTP_Set_File_Name(handle->device, file, new_name);

    LIBMTP_destroy_file_t(file);
  }

  free(new_name);

  if (ret != 0) {
    signal_mtp_error(env, handle->device, "Failed to rename object", object_id);
    return env->intern(env, "nil");
  }

  return env->intern(env, "t");
}

int
emacs_module_init(struct emacs_runtime *ert)
{
  if (ert->size < (ptrdiff_t)sizeof(*ert))
    return 1;

  emacs_env *env = ert->get_environment(ert);
  if (env->size < (ptrdiff_t)sizeof(*env))
    return 2;

  emacs_value defalias = env->intern(env, "defalias");
  emacs_value args[2];

  args[0] = env->intern(env, "mtp-module-init");
  args[1] = env->make_function(env, 0, 0, Fmtp_module_init, NULL, NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-version");
  args[1] = env->make_function(env, 0, 0, Fmtp_module_version, NULL, NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-backend-info");
  args[1] = env->make_function(env, 0, 0, Fmtp_module_backend_info, NULL, NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-detect");
  args[1] = env->make_function(env, 0, 0, Fmtp_module_detect, "Enumerate MTP devices. Returns list of plists with :manufacturer, :model, :serial, :bus, :devnum, :vendor-id, :product-id.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-open");
  args[1] = env->make_function(env, 2, 2, Fmtp_module_open, "Open MTP device at BUS and DEVNUM. Returns user-ptr device handle. Signals file-error on failure.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-close");
  args[1] = env->make_function(env, 1, 1, Fmtp_module_close, "Close MTP device HANDLE. Returns t. Idempotent.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-handle-alive-p");
  args[1] = env->make_function(env, 1, 1, Fmtp_module_handle_alive_p, "Check if HANDLE is alive. Returns t if device pointer is non-null, nil otherwise.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-storage-info");
  args[1] = env->make_function(env, 1, 1, Fmtp_module_storage_info, "Get storage info from HANDLE. Returns list of plists with :id, :description, :capacity, :free-space.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-debug-level");
  args[1] = env->make_function(env, 1, 1, Fmtp_module_debug_level, "Set libmtp debug LEVEL (0-9). Returns t.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-list-dir");
  args[1] = env->make_function(env, 3, 3, Fmtp_module_list_dir, "List directory contents for HANDLE at STORAGE-ID and PARENT-ID. Returns list of object plists.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-get-metadata");
  args[1] = env->make_function(env, 2, 2, Fmtp_module_get_metadata, "Get metadata for HANDLE and OBJECT-ID. Returns object plist or signals file-error.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-resolve-path");
  args[1] = env->make_function(env, 3, 3, Fmtp_module_resolve_path, "Resolve PATH on HANDLE at STORAGE-ID. Returns object plist or nil if not found.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-get-file");
  args[1] = env->make_function(env, 3, 3, Fmtp_module_get_file, "Download object OBJECT-ID from HANDLE to LOCAL-PATH. Returns LOCAL-PATH on success or signals file-error.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-send-file");
  args[1] = env->make_function(env, 5, 5, Fmtp_module_send_file, "Upload LOCAL-PATH to HANDLE at PARENT-ID in STORAGE-ID with FILENAME. Returns new object ID or signals file-error.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-delete");
  args[1] = env->make_function(env, 2, 2, Fmtp_module_delete, "Delete object OBJECT-ID from HANDLE. Returns t on success or signals file-error.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-mkdir");
  args[1] = env->make_function(env, 4, 4, Fmtp_module_mkdir, "Create folder NAME at PARENT-ID in STORAGE-ID on HANDLE. Returns new folder object ID or signals file-error.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-move");
  args[1] = env->make_function(env, 4, 4, Fmtp_module_move, "Move OBJECT-ID to NEW-PARENT-ID in STORAGE-ID on HANDLE. Returns t on success or signals file-error with MoveObject in message.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-rename");
  args[1] = env->make_function(env, 4, 4, Fmtp_module_rename, "Rename OBJECT-ID to NEW-NAME on HANDLE. IS-DIR non-nil for folders. Returns t on success or signals file-error.", NULL);
  env->funcall(env, defalias, 2, args);

  args[0] = env->intern(env, "mtp-module-folder-ids");
  args[1] = env->make_function(env, 1, 1, Fmtp_module_folder_ids, "Return list of all folder object IDs from HANDLE's folder tree.", NULL);
  env->funcall(env, defalias, 2, args);

  emacs_value provide = env->intern(env, "provide");
  emacs_value feature = env->intern(env, "mtp-module");
  env->funcall(env, provide, 1, &feature);

  return 0;
}
