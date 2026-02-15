;;; mtp-tramp.el --- Tramp integration for MTP devices -*- lexical-binding: t -*-

;; This file is part of mtp.el.

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Tramp method registration and file operation handlers for MTP devices.

;;; Code:

(require 'tramp)
(require 'mtp-backend)
(require 'cl-lib)

(defconst mtp-tramp-method
  (if (bound-and-true-p tramp-gvfs-enabled)
      (progn
        (display-warning 'mtp
                         "GVFS is active, registering MTP method as \"mtpfs\" to avoid conflict"
                         :warning)
        "mtpfs")
    "mtp")
  "Tramp method name for MTP devices.")

(defun mtp-tramp--register-method ()
  "Register the MTP Tramp method."
  (add-to-list 'tramp-methods
               `(,mtp-tramp-method))
  (add-to-list 'tramp-default-host-alist `(,mtp-tramp-method nil ""))
  (tramp-set-completion-function
   mtp-tramp-method '((mtp-tramp-parse-device-names ""))))

(if (null tramp--startup-hook)
    (mtp-tramp--register-method)
  (tramp--with-startup
   (mtp-tramp--register-method)))

(defun mtp-tramp-parse-device-names (_ignore)
  "Return a list of (nil host) tuples for MTP device completion."
  (condition-case nil
      (when (bound-and-true-p mtp-detect-program)
        (let ((devices (mtp-backend-detect mtp-detect-program)))
          (when devices
            (mapcar
             (lambda (device)
               (let* ((serial (plist-get device :serial))
                      (model (plist-get device :model))
                      (known (when (bound-and-true-p mtp-known-devices)
                               (alist-get serial mtp-known-devices nil nil #'equal)))
                      (name (or (plist-get known :name)
                                (replace-regexp-in-string " " "_" model))))
                 (list nil name)))
             devices))))
    (error nil)))

(defun mtp-tramp-build-object-tree (objects)
  "Build object-tree hash-table from flat OBJECTS list.
Each object plist is indexed by its :id.  Returns a hash-table
mapping object-id (integer) to object plist.

When duplicate IDs are encountered, preserves :type \\='dir if the
existing entry is a directory, preventing mtp-folders directory
entries from being incorrectly overwritten as files."
  (let ((tree (make-hash-table :test 'eql)))
    (dolist (obj objects)
      (when-let ((id (plist-get obj :id)))
        (let ((existing (gethash id tree)))
          (when (and existing (eq (plist-get existing :type) 'dir))
            (setq obj (plist-put (copy-sequence obj) :type 'dir))))
        (puthash id obj tree)))
    tree))

(defun mtp-tramp--fixup-storage-ids (object-tree device)
  "Fix up zero storage-ids in OBJECT-TREE using DEVICE's primary storage-id.
Updates OBJECT-TREE entries by replacing any :storage-id of 0
with the device's :storage-id from DEVICE plist."
  (let ((primary-storage-id (plist-get device :storage-id)))
    (when primary-storage-id
      (maphash
       (lambda (id obj)
         (when (zerop (plist-get obj :storage-id))
           (puthash id (plist-put (copy-sequence obj) :storage-id primary-storage-id)
                    object-tree)))
       object-tree))))

(defun mtp-tramp-build-path-index (object-tree)
  "Build path-index hash-table from OBJECT-TREE.
Returns two values: (1) hash-table mapping absolute paths to object-ids,
and (2) list of root object-ids.
Walks parent-id chains to reconstruct paths, memoizing results.
Orphaned objects (parent-id references nonexistent object) are skipped."
  (let ((path-index (make-hash-table :test 'equal))
        (path-cache (make-hash-table :test 'eql))
        (root-objects '()))
    (maphash
     (lambda (id obj)
       (let ((parent-id (plist-get obj :parent-id)))
         (when (zerop parent-id)
           (push id root-objects))
         (let ((path (mtp-tramp--build-path obj object-tree path-cache)))
           (when path
             (puthash path id path-index)))))
     object-tree)
    (list path-index root-objects)))

(defun mtp-tramp--build-path (obj object-tree path-cache)
  "Reconstruct absolute path for OBJ by walking parent chain.
OBJECT-TREE is the hash-table of all objects.
PATH-CACHE is a hash-table for memoized paths (id -> path).
Returns path string or nil if parent chain is broken."
  (let ((id (plist-get obj :id)))
    (or (gethash id path-cache)
        (let ((parent-id (plist-get obj :parent-id))
              (name (plist-get obj :name)))
          (cond
           ((zerop parent-id)
            (let ((path (concat "/" name)))
              (puthash id path path-cache)
              path))
           (t
            (when-let* ((parent-obj (gethash parent-id object-tree))
                        (parent-path (mtp-tramp--build-path parent-obj object-tree path-cache)))
              (let ((path (concat parent-path "/" name)))
                (puthash id path path-cache)
                path))))))))

(defun mtp-tramp-resolve-path (path-index object-tree path)
  "Look up PATH and return its object plist.
PATH-INDEX is a hash-table mapping paths to object-ids.
OBJECT-TREE is a hash-table mapping object-ids to object plists.
PATH is an absolute path string.
Returns the full object plist if found, or nil if not found."
  (when-let ((id (gethash path path-index)))
    (gethash id object-tree)))

(defun mtp-tramp-object-id (path-index path)
  "Look up PATH and return its object-id.
PATH-INDEX is a hash-table mapping paths to object-ids.
PATH is an absolute path string.
Returns the integer object-id if found, or nil if not found."
  (gethash path path-index))

(defun mtp-tramp-children (object-tree path-index path)
  "Return list of child object plists for directory PATH.
OBJECT-TREE is a hash-table mapping object-ids to object plists.
PATH-INDEX is a hash-table mapping paths to object-ids.
PATH is an absolute path string for a directory.
Returns a list of object plists whose :parent-id matches the
object-id of PATH.  For root path \"/\", returns all objects
with :parent-id equal to 0.  Returns nil if PATH does not exist
or has no children."
  (let ((parent-id
         (if (string= path "/")
             0
           (mtp-tramp-object-id path-index path))))
    (when parent-id
      (let ((children '()))
        (maphash
         (lambda (_id obj)
           (when (= (plist-get obj :parent-id) parent-id)
             (push obj children)))
         object-tree)
        children))))

(defconst mtp-tramp-file-name-handler-alist
  '((access-file . tramp-handle-access-file)
    (add-name-to-file . tramp-handle-add-name-to-file)
    (copy-directory . tramp-handle-copy-directory)
    (copy-file . mtp-tramp-handle-copy-file)
    (delete-directory . mtp-tramp-handle-delete-directory)
    (delete-file . mtp-tramp-handle-delete-file)
    (directory-file-name . tramp-handle-directory-file-name)
    (directory-files . tramp-handle-directory-files)
    (directory-files-and-attributes . mtp-tramp-handle-directory-files-and-attributes)
    (dired-compress-file . ignore)
    (dired-uncache . tramp-handle-dired-uncache)
    (exec-path . ignore)
    (expand-file-name . tramp-handle-expand-file-name)
    (file-accessible-directory-p . tramp-handle-file-accessible-directory-p)
    (file-acl . ignore)
    (file-attributes . mtp-tramp-handle-file-attributes)
    (file-directory-p . tramp-handle-file-directory-p)
    (file-equal-p . tramp-handle-file-equal-p)
    (file-executable-p . mtp-tramp-handle-file-executable-p)
    (file-exists-p . mtp-tramp-handle-file-exists-p)
    (file-group-gid . tramp-handle-file-group-gid)
    (file-in-directory-p . tramp-handle-file-in-directory-p)
    (file-local-name . tramp-handle-file-local-name)
    (file-local-copy . mtp-tramp-handle-file-local-copy)
    (file-locked-p . tramp-handle-file-locked-p)
    (file-modes . tramp-handle-file-modes)
    (file-name-all-completions . mtp-tramp-handle-file-name-all-completions)
    (file-name-as-directory . tramp-handle-file-name-as-directory)
    (file-name-case-insensitive-p . tramp-handle-file-name-case-insensitive-p)
    (file-name-completion . tramp-handle-file-name-completion)
    (file-name-directory . tramp-handle-file-name-directory)
    (file-name-nondirectory . tramp-handle-file-name-nondirectory)
    (file-newer-than-file-p . tramp-handle-file-newer-than-file-p)
    (file-notify-add-watch . ignore)
    (file-notify-rm-watch . ignore)
    (file-notify-valid-p . ignore)
    (file-ownership-preserved-p . ignore)
    (file-readable-p . mtp-tramp-handle-file-readable-p)
    (file-regular-p . tramp-handle-file-regular-p)
    (file-remote-p . tramp-handle-file-remote-p)
    (file-selinux-context . tramp-handle-file-selinux-context)
    (file-symlink-p . tramp-handle-file-symlink-p)
    (file-system-info . mtp-tramp-handle-file-system-info)
    (file-truename . tramp-handle-file-truename)
    (file-user-uid . tramp-handle-file-user-uid)
    (file-writable-p . mtp-tramp-handle-file-writable-p)
    (find-backup-file-name . tramp-handle-find-backup-file-name)
    (insert-directory . tramp-handle-insert-directory)
    (insert-file-contents . tramp-handle-insert-file-contents)
    (load . tramp-handle-load)
    (lock-file . tramp-handle-lock-file)
    (make-auto-save-file-name . mtp-tramp-handle-make-auto-save-file-name)
    (make-directory . mtp-tramp-handle-make-directory)
    (make-lock-file-name . tramp-handle-make-lock-file-name)
    (make-nearby-temp-file . tramp-handle-make-nearby-temp-file)
    (make-process . ignore)
    (make-symbolic-link . ignore)
    (process-file . ignore)
    (rename-file . mtp-tramp-handle-rename-file)
    (set-file-acl . ignore)
    (set-file-modes . ignore)
    (set-file-selinux-context . ignore)
    (set-file-times . ignore)
    (set-visited-file-modtime . tramp-handle-set-visited-file-modtime)
    (shell-command . ignore)
    (start-file-process . ignore)
    (substitute-in-file-name . tramp-handle-substitute-in-file-name)
    (temporary-file-directory . tramp-handle-temporary-file-directory)
    (tramp-get-home-directory . ignore)
    (tramp-get-remote-gid . mtp-tramp-handle-get-remote-gid)
    (tramp-get-remote-groups . ignore)
    (tramp-get-remote-uid . mtp-tramp-handle-get-remote-uid)
    (tramp-set-file-uid-gid . ignore)
    (unhandled-file-name-directory . ignore)
    (unlock-file . tramp-handle-unlock-file)
    (vc-registered . ignore)
    (verify-visited-file-modtime . tramp-handle-verify-visited-file-modtime)
    (write-region . mtp-tramp-handle-write-region))
  "Alist of handler functions for Tramp MTP method.")

(defun mtp-tramp-handle-make-auto-save-file-name ()
  "Return a local auto-save file name for MTP buffers.
MTP does not expose a reliable writable temp area like \"/tmp\" and
Tramp's default auto-save path logic can recurse into unsupported
remote temp resolution for this method.  Keep auto-save files local."
  (let* ((src (or buffer-file-name (buffer-name) "mtp-buffer"))
         (base (file-name-nondirectory (directory-file-name src)))
         (digest (substring (md5 src) 0 8)))
    (expand-file-name (format "#mtp.%s.%s#" base digest)
                      temporary-file-directory)))

(defsubst mtp-tramp-file-name-p (vec-or-filename)
  "Check if VEC-OR-FILENAME is for MTP."
  (and-let* ((vec (tramp-ensure-dissected-file-name vec-or-filename))
             ((string= (tramp-file-name-method vec) mtp-tramp-method)))))

(defvar mtp-tramp--handler-depth 0)

(defun mtp-tramp-file-name-handler (operation &rest args)
  "Invoke the MTP handler for OPERATION.
First arg specifies the OPERATION, second arg ARGS to pass to the OPERATION."
  (let ((mtp-tramp--handler-depth (1+ mtp-tramp--handler-depth)))
    (when (= mtp-tramp--handler-depth 20)
      (message "MTP handler depth %d: %S %S" mtp-tramp--handler-depth operation
               (mapcar (lambda (a) (if (stringp a) a (type-of a))) args)))
    (when (> mtp-tramp--handler-depth 50)
      (error "MTP handler recursion at depth %d: %S" mtp-tramp--handler-depth operation))
    (if-let* ((fn (assoc operation mtp-tramp-file-name-handler-alist)))
        (save-match-data (apply (cdr fn) args))
      (tramp-run-real-handler operation args))))

(defun mtp-tramp--register-handler ()
  "Register the MTP file name handler."
  (tramp-register-foreign-file-name-handler
   #'mtp-tramp-file-name-p #'mtp-tramp-file-name-handler))

(if (null tramp--startup-hook)
    (mtp-tramp--register-handler)
  (tramp--with-startup
   (mtp-tramp--register-handler)))

(defun mtp-tramp-handle-copy-file
    (filename newname &optional ok-if-already-exists keep-date
              preserve-uid-gid preserve-extended-attributes)
  "Like `copy-file' for Tramp MTP files.
FILENAME NEWNAME OK-IF-ALREADY-EXISTS KEEP-DATE are handled.
Supports all directions: local-to-device, device-to-local,
device-to-device, local-to-local.
PRESERVE-UID-GID and PRESERVE-EXTENDED-ATTRIBUTES are
passed through for local-to-local."
  (setq filename (expand-file-name filename)
        newname (expand-file-name newname))
  (let ((t1 (tramp-tramp-file-p filename))
        (t2 (tramp-tramp-file-p newname)))
    (cond
     ((and t1 (not t2))
      (with-parsed-tramp-file-name filename nil
        (mtp-tramp-maybe-open-connection v)
        (if (mtp-tramp--module-backend-p v)
            (let* ((normalized-source (mtp-tramp--normalize-path localname))
                   (source-id (mtp-tramp--module-resolve v normalized-source)))
              (unless source-id
                (tramp-error v 'file-missing "Source file does not exist: %s" filename))
              (when (and (not ok-if-already-exists)
                         (file-exists-p newname))
                (tramp-error v 'file-already-exists newname))
              (with-tramp-progress-reporter
                  v 3 (format "Copying %s to %s" filename newname)
                (mtp-backend-get-file source-id newname v))))
          (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
                 (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
                 (normalized-source (mtp-tramp--normalize-path localname))
                 (source-id (gethash normalized-source path-index)))
            (unless source-id
              (tramp-error v 'file-missing "Source file does not exist: %s" filename))
            (when (and (not ok-if-already-exists)
                       (file-exists-p newname))
              (tramp-error v 'file-already-exists newname))
            (with-tramp-progress-reporter
                v 3 (format "Copying %s to %s" filename newname)
              (mtp-backend-get-file (symbol-value 'mtp-getfile-program)
                                    source-id
                                    newname))
            (when keep-date
              (let* ((source-obj (gethash source-id object-tree))
                     (mtime (plist-get source-obj :mtime)))
                (when mtime
                  (set-file-times newname (seconds-to-time mtime))))))))
     ((and t1 t2)
      (with-parsed-tramp-file-name filename v1
        (mtp-tramp-maybe-open-connection v1)
        (let* ((normalized-source (mtp-tramp--normalize-path (tramp-file-name-localname v1)))
               (source-id (if (mtp-tramp--module-backend-p v1)
                              (mtp-tramp--module-resolve v1 normalized-source)
                            (gethash normalized-source (mtp-tramp--get-cache v1 "mtp-path-index")))))
          (unless source-id
            (tramp-error v1 'file-missing "Source file does not exist: %s" filename))
          (with-parsed-tramp-file-name newname v2
            (mtp-tramp-maybe-open-connection v2)
            (let* ((normalized-dest (mtp-tramp--normalize-path (tramp-file-name-localname v2)))
                   (existing-id (if (mtp-tramp--module-backend-p v2)
                                    (mtp-tramp--module-resolve v2 normalized-dest)
                                  (gethash normalized-dest (mtp-tramp--get-cache v2 "mtp-path-index")))))
              (when (and (not ok-if-already-exists) existing-id)
                (tramp-error v2 'file-already-exists newname))
              (let ((temp-file (tramp-compat-make-temp-file filename)))
                (unwind-protect
                    (progn
                      (with-parsed-tramp-file-name filename v1
                        (with-tramp-progress-reporter
                            v1 3 (format "Downloading %s to temp" filename)
                          (if (mtp-tramp--module-backend-p v1)
                              (mtp-backend-get-file source-id temp-file v1)
                            (mtp-backend-get-file (symbol-value 'mtp-getfile-program)
                                                  source-id
                                                  temp-file))))
                      (with-parsed-tramp-file-name newname v2
                        (when (and ok-if-already-exists existing-id)
                          (with-tramp-progress-reporter
                              v2 3 (format "Deleting existing file at %s" newname)
                            (if (mtp-tramp--module-backend-p v2)
                                (mtp-backend-delete-file normalized-dest v2)
                              (mtp-backend-delete-file (symbol-value 'mtp-delfile-program) existing-id))))
                        (let* ((parent-path (file-name-directory (directory-file-name (tramp-file-name-localname v2))))
                               (normalized-parent (mtp-tramp--normalize-path parent-path))
                               (parent-id (if (mtp-tramp--module-backend-p v2)
                                              (if (string= normalized-parent "/")
                                                  0
                                                (mtp-tramp--module-resolve v2 normalized-parent))
                                            (if (string= normalized-parent "/")
                                                0
                                              (plist-get (mtp-tramp-resolve-path
                                                          (mtp-tramp--get-cache v2 "mtp-path-index")
                                                          (mtp-tramp--get-cache v2 "mtp-object-tree")
                                                          normalized-parent)
                                                         :id)))))
                          (unless parent-id
                            (tramp-error v2 'file-error "Parent directory does not exist: %s" parent-path))
                          (with-tramp-progress-reporter
                              v2 3 (format "Uploading temp to %s" newname)
                            (if (mtp-tramp--module-backend-p v2)
                                (let ((storage-id (mtp-tramp--module-storage-id-for-parent v2 parent-id)))
                                  (mtp-backend-send-file nil temp-file parent-id storage-id v2))
                              (let* ((dest-device (mtp-tramp--get-cache v2 "mtp-device"))
                                     (dest-object-tree (mtp-tramp--get-cache v2 "mtp-object-tree"))
                                     (dest-path-index (mtp-tramp--get-cache v2 "mtp-path-index"))
                                     (storage-id (if (string= normalized-parent "/")
                                                     (plist-get dest-device :storage-id)
                                                   (plist-get (mtp-tramp-resolve-path dest-path-index dest-object-tree normalized-parent) :storage-id))))
                                (mtp-backend-send-file (symbol-value 'mtp-sendfile-program)
                                                       temp-file
                                                       parent-id
                                                       storage-id)))
                          (if (mtp-tramp--module-backend-p v2)
                              (tramp-flush-file-properties v2 (tramp-file-name-localname v2))
                            (mtp-tramp--refresh-cache v2))))))
                  (when (file-exists-p temp-file)
                    (delete-file temp-file)))))))))
     ((and (not t1) t2)
      (with-parsed-tramp-file-name newname nil
        (mtp-tramp-maybe-open-connection v)
        (if (mtp-tramp--module-backend-p v)
            (let* ((normalized-dest (mtp-tramp--normalize-path localname))
                   (existing-id (mtp-tramp--module-resolve v normalized-dest)))
              (when (and (not ok-if-already-exists) existing-id)
                (tramp-error v 'file-already-exists newname))
              (when (and ok-if-already-exists existing-id)
                (with-tramp-progress-reporter
                    v 3 (format "Deleting existing file at %s" newname)
                  (mtp-backend-delete-file normalized-dest v)))
              (let* ((parent-path (file-name-directory (directory-file-name localname)))
                     (normalized-parent (mtp-tramp--normalize-path parent-path))
                     (parent-id (if (string= normalized-parent "/")
                                    0
                                  (mtp-tramp--module-resolve v normalized-parent))))
                (unless parent-id
                  (tramp-error v 'file-error "Parent directory does not exist: %s" parent-path))
                (let ((storage-id (mtp-tramp--module-storage-id-for-parent v parent-id)))
                  (with-tramp-progress-reporter
                      v 3 (format "Copying %s to %s" filename newname)
                    (mtp-backend-send-file nil filename parent-id storage-id v))
                  (tramp-flush-file-properties v localname))))
          (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
                 (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
                 (device (mtp-tramp--get-cache v "mtp-device"))
                 (normalized-dest (mtp-tramp--normalize-path localname))
                 (existing-id (gethash normalized-dest path-index)))
            (when (and (not ok-if-already-exists) existing-id)
              (tramp-error v 'file-already-exists newname))
            (when (and ok-if-already-exists existing-id)
              (with-tramp-progress-reporter
                  v 3 (format "Deleting existing file at %s" newname)
                (mtp-backend-delete-file (symbol-value 'mtp-delfile-program) existing-id)))
            (let* ((parent-path (file-name-directory (directory-file-name localname)))
                   (normalized-parent (mtp-tramp--normalize-path parent-path))
                   (parent-id nil)
                   (storage-id nil))
              (cond
               ((string= normalized-parent "/")
                (setq parent-id 0
                      storage-id (plist-get device :storage-id)))
               (t
                (let ((parent-obj (mtp-tramp-resolve-path path-index object-tree normalized-parent)))
                  (unless parent-obj
                    (tramp-error v 'file-error "Parent directory does not exist: %s" parent-path))
                  (setq parent-id (plist-get parent-obj :id)
                        storage-id (plist-get parent-obj :storage-id)))))
              (with-tramp-progress-reporter
                  v 3 (format "Copying %s to %s" filename newname)
                (mtp-backend-send-file (symbol-value 'mtp-sendfile-program)
                                       filename
                                       parent-id
                                       storage-id))
              (mtp-tramp--refresh-cache v))))))
     ((and (not t1) (not t2))
      (tramp-run-real-handler 'copy-file
                              (list filename newname ok-if-already-exists keep-date
                                    preserve-uid-gid preserve-extended-attributes)))
     (t
      (tramp-error nil 'file-error "Unsupported copy direction: %s to %s" filename newname)))))

(defun mtp-tramp--collect-descendants (object-tree parent-id)
  "Collect all descendant object IDs depth-first from OBJECT-TREE.
PARENT-ID is the object ID whose descendants to collect.
Returns a list of object IDs sorted deepest-first."
  (let ((descendants '()))
    (maphash
     (lambda (id obj)
       (when (= (plist-get obj :parent-id) parent-id)
         (setq descendants (append descendants
                                   (mtp-tramp--collect-descendants object-tree id)
                                   (list id)))))
     object-tree)
    descendants))

(defun mtp-tramp-handle-delete-directory (directory &optional recursive trash)
  "Like `delete-directory' for Tramp MTP files.
DIRECTORY is the directory to delete.
RECURSIVE if non-nil, delete contents recursively.
TRASH is accepted but ignored; MTP does not support trash."
  (ignore trash)
  (with-parsed-tramp-file-name directory nil
    (mtp-tramp-maybe-open-connection v)
    (if (mtp-tramp--module-backend-p v)
        (let* ((normalized (mtp-tramp--normalize-path localname))
               (object-id (mtp-tramp--module-resolve v normalized)))
          (unless object-id
            (tramp-error v 'file-missing "Directory not found" directory))
          (let ((children (mtp-tramp--module-list-children v object-id)))
            (when (and children (not recursive))
              (tramp-error v 'file-error "Directory not empty: %s" directory))
            (when recursive
              (let ((descendants (mtp-tramp--module-collect-descendants v object-id)))
                (dolist (desc-id descendants)
                  (mtp-backend-delete-file nil desc-id v)))))
          (with-tramp-progress-reporter v 3 (format "Deleting directory %s" directory)
            (mtp-backend-delete-file nil object-id v))
          (tramp-flush-file-properties v localname))
      (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
             (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
             (normalized (mtp-tramp--normalize-path localname))
             (object-id (mtp-tramp-object-id path-index normalized)))
        (unless object-id
          (tramp-error v 'file-missing "Directory not found" directory))
        (let ((children (mtp-tramp-children object-tree path-index normalized)))
          (when (and children (not recursive))
            (tramp-error v 'file-error "Directory not empty: %s" directory))
          (when recursive
            (let ((descendants (mtp-tramp--collect-descendants object-tree object-id)))
              (dolist (desc-id descendants)
                (mtp-backend-delete-file (symbol-value 'mtp-delfile-program) desc-id)))))
        (with-tramp-progress-reporter v 3 (format "Deleting directory %s" directory)
          (mtp-backend-delete-file (symbol-value 'mtp-delfile-program) object-id))
        (mtp-tramp--refresh-cache v)))))

(defun mtp-tramp-handle-delete-file (filename &optional trash)
  "Like `delete-file' for Tramp MTP files.
FILENAME is the file to delete.
TRASH is accepted but ignored; MTP does not support trash."
  (ignore trash)
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (if (mtp-tramp--module-backend-p v)
        (let* ((normalized (mtp-tramp--normalize-path localname))
               (object-id (mtp-tramp--module-resolve v normalized)))
          (unless object-id
            (tramp-error v 'file-missing "File not found" filename))
          (with-tramp-progress-reporter v 3 (format "Deleting %s" filename)
            (mtp-backend-delete-file normalized v))
          (tramp-flush-file-properties v localname))
      (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
             (normalized (mtp-tramp--normalize-path localname))
             (object-id (mtp-tramp-object-id path-index normalized)))
        (unless object-id
          (tramp-error v 'file-missing "File not found" filename))
        (with-tramp-progress-reporter v 3 (format "Deleting %s" filename)
          (mtp-backend-delete-file (symbol-value 'mtp-delfile-program) object-id))
        (mtp-tramp--refresh-cache v)))))

(defun mtp-tramp--get-cache (vec property)
  "Get connection property PROPERTY from VEC."
  (tramp-get-connection-property vec property))

(defun mtp-tramp--module-backend-p (vec)
  "Return non-nil when VEC is a module backend connection."
  (eq 'module (or (tramp-get-connection-property vec "mtp-backend-type") 'cli)))

(defun mtp-tramp--module-resolve (vec path)
  "Resolve PATH to object-id using module backend.
VEC is the Tramp connection vector.
PATH is the absolute path to resolve.
Returns object-id or nil if not found.
For root path \"/\", returns 0."
  (if (string= path "/")
      0
    (let ((handle (tramp-get-connection-property vec "mtp-device-handle" nil)))
      (when handle
        (mtp-backend-resolve-path handle path vec)))))

(defun mtp-tramp--module-storage-id-for-parent (vec parent-id)
  "Get storage-id for PARENT-ID using module backend.
VEC is the Tramp connection vector.
PARENT-ID is the parent object-id (0 for root).
Returns storage-id (0 for libmtp default if parent-id is 0)."
  (if (zerop parent-id)
      0
    (let ((handle (tramp-get-connection-property vec "mtp-device-handle" nil)))
      (if handle
          (or (plist-get (mtp-module-get-metadata handle parent-id) :storage-id) 0)
        0))))

(defun mtp-tramp--module-list-children (vec object-id)
  "List children of OBJECT-ID using module backend.
VEC is the Tramp connection vector.
OBJECT-ID is the parent directory object-id (0 for root).
Returns list of object plists with :id, :name, :type, :size, :mtime."
  (let ((handle (tramp-get-connection-property vec "mtp-device-handle" nil)))
    (when handle
      (mtp-backend-list-dir handle object-id vec))))

(defun mtp-tramp--module-collect-descendants (vec parent-id)
  "Collect all descendant object IDs depth-first using module backend.
VEC is the Tramp connection vector.
PARENT-ID is the object ID whose descendants to collect.
Returns a list of object IDs sorted deepest-first."
  (let ((descendants '())
        (children (mtp-tramp--module-list-children vec parent-id)))
    (dolist (child children)
      (let ((child-id (plist-get child :id))
            (child-type (plist-get child :type)))
        (when (eq child-type 'dir)
          (setq descendants (append descendants
                                    (mtp-tramp--module-collect-descendants vec child-id))))
        (push child-id descendants)))
    (nreverse descendants)))

(defun mtp-tramp-handle-get-remote-uid (vec id-format)
  "Return the uid for VEC in ID-FORMAT.
ID-FORMAT valid values are `string' and `integer'."
  (tramp-get-connection-property vec (format "uid-%s" id-format)))

(defun mtp-tramp-handle-get-remote-gid (vec id-format)
  "Return the gid for VEC in ID-FORMAT.
ID-FORMAT valid values are `string' and `integer'."
  (tramp-get-connection-property vec (format "gid-%s" id-format)))

(defun mtp-tramp--normalize-path (path)
  "Normalize PATH by removing trailing slashes."
  (if (and (> (length path) 1) (string-suffix-p "/" path))
      (substring path 0 -1)
    path))

(defun mtp-tramp--object-to-attributes (obj vec &optional id-format)
  "Convert MTP object plist OBJ to file attributes format.
VEC is the Tramp file name vector.
ID-FORMAT determines uid/gid type: `integer' for numeric, otherwise string.
Returns an 11-element list as described by the `file-attributes' function."
  (let* ((type (plist-get obj :type))
         (size (plist-get obj :size))
         (mtime (plist-get obj :mtime))
         (id-key (if (eq id-format 'integer) "integer" "string"))
         (uid (mtp-tramp--get-cache vec (concat "uid-" id-key)))
         (gid (mtp-tramp--get-cache vec (concat "gid-" id-key)))
         (obj-id (plist-get obj :id)))
    (list
     (if (eq type 'dir) t nil)
     1
     uid
     gid
     tramp-time-dont-know
     (if (and mtime (> mtime 0))
         (seconds-to-time mtime)
       tramp-time-dont-know)
     tramp-time-dont-know
     size
     (if (eq type 'dir) "drwxr-xr-x" "-rw-r--r--")
     obj-id
     0)))

(defun mtp-tramp--root-attributes (vec &optional id-format)
  "Return file attributes for the MTP root directory.
VEC is the Tramp file name vector.
ID-FORMAT determines uid/gid type."
  (let* ((id-key (if (eq id-format 'integer) "integer" "string"))
         (uid (mtp-tramp--get-cache vec (concat "uid-" id-key)))
         (gid (mtp-tramp--get-cache vec (concat "gid-" id-key))))
    (list t 1 uid gid
          tramp-time-dont-know tramp-time-dont-know tramp-time-dont-know
          0 "drwxr-xr-x" 0 0)))

(defun mtp-tramp-handle-file-attributes (filename &optional id-format)
  "Like `file-attributes' for Tramp MTP files.
FILENAME is the file name to get attributes for.
ID-FORMAT determines uid/gid type: `integer' for numeric, otherwise string."
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (let ((normalized (mtp-tramp--normalize-path localname)))
      (if (string= normalized "/")
          (mtp-tramp--root-attributes v id-format)
        (if (mtp-tramp--module-backend-p v)
            (when-let ((object-id (mtp-tramp--module-resolve v normalized)))
              (let* ((parent-path (file-name-directory (directory-file-name normalized)))
                     (parent-id (if (string= parent-path "/")
                                    0
                                  (mtp-tramp--module-resolve v (mtp-tramp--normalize-path parent-path))))
                     (children (when parent-id (mtp-tramp--module-list-children v parent-id)))
                     (obj (cl-find-if (lambda (child) (= (plist-get child :id) object-id)) children)))
                (when obj
                  (mtp-tramp--object-to-attributes obj v id-format))))
          (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
                 (object-tree (mtp-tramp--get-cache v "mtp-object-tree")))
            (when-let ((obj (mtp-tramp-resolve-path path-index object-tree normalized)))
              (mtp-tramp--object-to-attributes obj v id-format))))))))

(defun mtp-tramp-handle-file-exists-p (filename)
  "Like `file-exists-p' for Tramp MTP files.
FILENAME is the file name to check."
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (let ((normalized (mtp-tramp--normalize-path localname)))
      (if (mtp-tramp--module-backend-p v)
          (or (string= normalized "/")
              (not (null (mtp-tramp--module-resolve v normalized))))
        (let ((path-index (mtp-tramp--get-cache v "mtp-path-index")))
          (or (string= normalized "/")
              (not (null (gethash normalized path-index)))))))))

(defun mtp-tramp-handle-directory-files-and-attributes
    (directory &optional full match nosort id-format count)
  "Like `directory-files-and-attributes' for Tramp MTP files.
DIRECTORY is the directory to list.
FULL, MATCH, NOSORT, ID-FORMAT, COUNT are optional parameters."
  (with-parsed-tramp-file-name directory nil
    (mtp-tramp-maybe-open-connection v)
    (let ((normalized (mtp-tramp--normalize-path localname)))
      (if (mtp-tramp--module-backend-p v)
          (let* ((object-id (if (string= normalized "/")
                                0
                              (mtp-tramp--module-resolve v normalized)))
                 (children (when object-id (mtp-tramp--module-list-children v object-id)))
                 (result '()))
            (when children
              (dolist (child children)
                (let* ((name (plist-get child :name))
                       (attrs (mtp-tramp--object-to-attributes child v id-format)))
                  (when (or (not match) (string-match-p match name))
                    (push (cons (if full (concat directory name) name) attrs) result)))))
            (let* ((dir-attrs (mtp-tramp--root-attributes v id-format))
                   (parent-attrs dir-attrs))
              (when dir-attrs
                (push (cons (if full (concat directory ".") ".") dir-attrs) result))
              (when parent-attrs
                (push (cons (if full (concat directory "..") "..") parent-attrs) result)))
            (unless nosort
              (setq result (sort result (lambda (a b) (string< (car a) (car b))))))
            (when (and count (> count 0))
              (setq result (seq-take result count)))
            result)
        (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
               (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
               (children (mtp-tramp-children object-tree path-index normalized))
               (result '()))
          (when children
            (dolist (child children)
              (let* ((name (plist-get child :name))
                     (attrs (mtp-tramp--object-to-attributes child v id-format)))
                (when (or (not match) (string-match-p match name))
                  (push (cons (if full (concat directory name) name) attrs) result)))))
          (let* ((dir-attrs (if (string= normalized "/")
                                (mtp-tramp--root-attributes v id-format)
                              (when-let ((dir-obj (mtp-tramp-resolve-path path-index object-tree normalized)))
                                (mtp-tramp--object-to-attributes dir-obj v id-format))))
                 (parent-attrs (if (string= normalized "/")
                                   dir-attrs
                                 (let ((parent-path (file-name-directory (directory-file-name normalized))))
                                   (when-let ((parent-obj (mtp-tramp-resolve-path path-index object-tree parent-path)))
                                     (mtp-tramp--object-to-attributes parent-obj v id-format))))))
            (when dir-attrs
              (push (cons (if full (concat directory ".") ".") dir-attrs) result))
            (when parent-attrs
              (push (cons (if full (concat directory "..") "..") parent-attrs) result)))
          (unless nosort
            (setq result (sort result (lambda (a b) (string< (car a) (car b))))))
          (when (and count (> count 0))
            (setq result (seq-take result count)))
          result)))))

(defun mtp-tramp-handle-file-executable-p (filename)
  "Like `file-executable-p' for Tramp MTP files.
MTP files are never executable.
FILENAME is currently ignored for correctness."
  (with-parsed-tramp-file-name filename nil
    (ignore v localname)
    nil))

(defun mtp-tramp-handle-file-local-copy (filename)
  "Like `file-local-copy' for Tramp MTP files.
FILENAME is the remote file name to download.
Returns a local temp file path containing the file contents.
Signals file-missing if FILENAME does not exist on the device."
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (let ((normalized (mtp-tramp--normalize-path localname)))
      (if (mtp-tramp--module-backend-p v)
          (let ((object-id (mtp-tramp--module-resolve v normalized)))
            (unless object-id
              (tramp-error v 'file-missing "File not found" filename))
            (let ((tmpfile (tramp-compat-make-temp-file filename)))
              (with-tramp-progress-reporter
                  v 3 (format "Fetching %s to tmp file %s" filename tmpfile)
                (mtp-backend-get-file (symbol-value 'mtp-getfile-program)
                                      object-id
                                      tmpfile
                                      v))
              tmpfile))
        (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
               (object-id (mtp-tramp-object-id path-index normalized)))
          (unless object-id
            (tramp-error v 'file-missing "File not found" filename))
          (let ((tmpfile (tramp-compat-make-temp-file filename)))
            (with-tramp-progress-reporter
                v 3 (format "Fetching %s to tmp file %s" filename tmpfile)
              (mtp-backend-get-file (symbol-value 'mtp-getfile-program)
                                    object-id
                                    tmpfile))
            tmpfile))))))

(defun mtp-tramp-handle-file-name-all-completions (filename directory)
  "Like `file-name-all-completions' for Tramp MTP files.
FILENAME is the prefix to match against.
DIRECTORY is the directory to list completions from."
  (with-parsed-tramp-file-name (expand-file-name directory) nil
    (mtp-tramp-maybe-open-connection v)
    (let ((normalized (mtp-tramp--normalize-path localname)))
      (if (mtp-tramp--module-backend-p v)
          (let* ((object-id (if (string= normalized "/")
                                0
                              (mtp-tramp--module-resolve v normalized)))
                 (children (when object-id (mtp-tramp--module-list-children v object-id))))
            (when children
              (let ((candidates '()))
                (dolist (child children)
                  (let* ((name (plist-get child :name))
                         (type (plist-get child :type))
                         (entry (if (eq type 'dir)
                                    (concat name "/")
                                  name)))
                    (push entry candidates)))
                (all-completions filename candidates))))
        (let* ((object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
               (path-index (mtp-tramp--get-cache v "mtp-path-index"))
               (children (mtp-tramp-children object-tree path-index normalized)))
          (when children
            (let ((candidates '()))
              (dolist (child children)
                (let* ((name (plist-get child :name))
                       (type (plist-get child :type))
                       (entry (if (eq type 'dir)
                                      (concat name "/")
                                    name)))
                  (push entry candidates)))
              (all-completions filename candidates))))))))

(defun mtp-tramp-handle-file-readable-p (filename)
  "Like `file-readable-p' for Tramp MTP files.
FILENAME is the file name to check."
  (mtp-tramp-handle-file-exists-p filename))

(defun mtp-tramp-handle-file-system-info (filename)
  "Like `file-system-info' for Tramp MTP files.
FILENAME is the file name to get system info for.
Returns (TOTAL FREE AVAIL) from device storage properties."
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (if (mtp-tramp--module-backend-p v)
        (let* ((handle (tramp-get-connection-property v "mtp-device-handle" nil))
               (storage-info (mtp-module-storage-info handle))
               (storage (car storage-info))
               (total (plist-get storage :capacity))
               (free (plist-get storage :free-space)))
          (list total free free))
      (let* ((device (mtp-tramp--get-cache v "mtp-device"))
             (total (plist-get device :storage-total))
             (free (plist-get device :storage-free)))
        (list total free free)))))

(defun mtp-tramp-handle-file-writable-p (filename)
  "Like `file-writable-p' for Tramp MTP files.
All MTP files are considered writable.
FILENAME is parsed for correctness."
  (with-parsed-tramp-file-name filename nil
    (ignore v localname)
    t))

(defun mtp-tramp-handle-make-directory (dir &optional parents)
  "Like `make-directory' for Tramp MTP files.
DIR is the directory to create.
PARENTS if non-nil, create intermediate directories as needed."
  (with-parsed-tramp-file-name dir nil
    (mtp-tramp-maybe-open-connection v)
    (if (mtp-tramp--module-backend-p v)
        (let* ((normalized (mtp-tramp--normalize-path localname)))
          (unless (and parents (mtp-tramp--module-resolve v normalized))
            (when (mtp-tramp--module-resolve v normalized)
              (tramp-error v 'file-already-exists dir))
            (if parents
                (let* ((components (split-string normalized "/" t))
                       (current-path "")
                       (parent-id 0))
                  (dolist (component components)
                    (let ((test-path (concat current-path "/" component)))
                      (if-let ((obj-id (mtp-tramp--module-resolve v test-path)))
                          (progn
                            (setq parent-id obj-id
                                  current-path test-path))
                        (let ((storage-id (mtp-tramp--module-storage-id-for-parent v parent-id)))
                          (with-tramp-progress-reporter
                              v 3 (format "Creating directory %s" test-path)
                            (mtp-backend-make-directory nil component parent-id storage-id v)
                            (tramp-flush-file-properties v test-path)
                            (if-let ((new-obj-id (mtp-tramp--module-resolve v test-path)))
                                (setq parent-id new-obj-id
                                      current-path test-path)
                              (tramp-error v 'file-error "Failed to create directory: %s" test-path))))))))
              (let* ((parent-path (file-name-directory (directory-file-name localname)))
                     (normalized-parent (mtp-tramp--normalize-path parent-path))
                     (dir-name (file-name-nondirectory (directory-file-name localname)))
                     (parent-id (if (string= normalized-parent "/")
                                    0
                                  (mtp-tramp--module-resolve v normalized-parent))))
                (unless parent-id
                  (tramp-error v 'file-error "Parent directory does not exist: %s" parent-path))
                (let ((storage-id (mtp-tramp--module-storage-id-for-parent v parent-id)))
                  (with-tramp-progress-reporter
                      v 3 (format "Creating directory %s" dir)
                    (mtp-backend-make-directory nil dir-name parent-id storage-id v)
                    (tramp-flush-file-properties v localname)))))))
      (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
             (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
             (device (mtp-tramp--get-cache v "mtp-device"))
             (normalized (mtp-tramp--normalize-path localname)))
        (unless (and parents (gethash normalized path-index))
          (when (gethash normalized path-index)
            (tramp-error v 'file-already-exists dir))
          (if parents
              (let* ((components (split-string normalized "/" t))
                     (current-path "")
                     (parent-id 0)
                     (storage-id (plist-get device :storage-id)))
                (dolist (component components)
                  (let ((test-path (concat current-path "/" component)))
                    (if-let ((obj-id (gethash test-path path-index)))
                        (let ((obj (gethash obj-id object-tree)))
                          (unless (eq (plist-get obj :type) 'dir)
                            (tramp-error v 'file-error "Not a directory: %s" test-path))
                          (setq parent-id obj-id
                                storage-id (plist-get obj :storage-id)
                                current-path test-path))
                      (with-tramp-progress-reporter
                          v 3 (format "Creating directory %s" test-path)
                        (mtp-backend-make-directory (symbol-value 'mtp-newfolder-program)
                                                    component
                                                    parent-id
                                                    storage-id)
                        (mtp-tramp--refresh-cache v)
                        (setq path-index (mtp-tramp--get-cache v "mtp-path-index")
                              object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
                        (if-let ((new-obj-id (gethash test-path path-index)))
                            (let ((new-obj (gethash new-obj-id object-tree)))
                              (setq parent-id new-obj-id
                                    storage-id (plist-get new-obj :storage-id)
                                    current-path test-path))
                          (tramp-error v 'file-error "Failed to create directory: %s" test-path)))))))
            (let* ((parent-path (file-name-directory (directory-file-name localname)))
                   (normalized-parent (mtp-tramp--normalize-path parent-path))
                   (dir-name (file-name-nondirectory (directory-file-name localname)))
                   (parent-id nil)
                   (storage-id nil))
              (cond
               ((string= normalized-parent "/")
                (setq parent-id 0
                      storage-id (plist-get device :storage-id)))
               (t
                (let ((parent-obj (mtp-tramp-resolve-path path-index object-tree normalized-parent)))
                  (unless parent-obj
                    (tramp-error v 'file-error "Parent directory does not exist: %s" parent-path))
                  (setq parent-id (plist-get parent-obj :id)
                        storage-id (plist-get parent-obj :storage-id)))))
              (with-tramp-progress-reporter
                  v 3 (format "Creating directory %s" dir)
                (mtp-backend-make-directory (symbol-value 'mtp-newfolder-program)
                                            dir-name
                                            parent-id
                                            storage-id)
                (mtp-tramp--refresh-cache v)))))))))



(defun mtp-tramp-handle-rename-file
    (filename newname &optional ok-if-already-exists)
  "Like `rename-file' for Tramp MTP files.
FILENAME is the source file name.
NEWNAME is the destination file name.
OK-IF-ALREADY-EXISTS if non-nil allows overwriting existing destination."
  (setq filename (expand-file-name filename)
        newname (expand-file-name newname))
  (let ((t1 (mtp-tramp-file-name-p filename))
        (t2 (mtp-tramp-file-name-p newname)))
    (cond
     ((and t1 t2)
      (with-parsed-tramp-file-name filename v1
        (with-parsed-tramp-file-name newname v2
          (unless (string= (tramp-file-name-host v1)
                           (tramp-file-name-host v2))
            (tramp-error v1 'file-error
                         "Cross-device rename not supported: %s to %s"
                         filename newname))
          (mtp-tramp-maybe-open-connection v1)
          (if (mtp-tramp--module-backend-p v1)
              (let* ((normalized-source (mtp-tramp--normalize-path (tramp-file-name-localname v1)))
                     (normalized-dest (mtp-tramp--normalize-path (tramp-file-name-localname v2)))
                     (source-id (mtp-tramp--module-resolve v1 normalized-source)))
                (unless source-id
                  (tramp-error v1 'file-missing "File not found" filename))
                (when (and (not ok-if-already-exists)
                           (mtp-tramp--module-resolve v1 normalized-dest))
                  (tramp-error v1 'file-already-exists newname))
                (let* ((source-dir (file-name-directory (directory-file-name (tramp-file-name-localname v1))))
                       (normalized-source-dir (mtp-tramp--normalize-path source-dir))
                       (source-parent-id (if (string= normalized-source-dir "/")
                                             0
                                           (mtp-tramp--module-resolve v1 normalized-source-dir)))
                       (dest-dir (file-name-directory (directory-file-name (tramp-file-name-localname v2))))
                       (normalized-dest-dir (mtp-tramp--normalize-path dest-dir))
                       (new-name (file-name-nondirectory (directory-file-name (tramp-file-name-localname v2))))
                       (dest-parent-id (if (string= normalized-dest-dir "/")
                                           0
                                         (mtp-tramp--module-resolve v1 normalized-dest-dir))))
                  (unless dest-parent-id
                    (tramp-error v1 'file-error "Destination directory does not exist: %s" dest-dir))
                  (let ((storage-id (mtp-tramp--module-storage-id-for-parent v1 dest-parent-id)))
                    (with-tramp-progress-reporter
                        v1 3 (format "Renaming %s to %s" filename newname)
                      (mtp-backend-rename-file nil nil nil source-id dest-parent-id storage-id new-name v1 source-parent-id))
                    (tramp-flush-file-properties v1 (tramp-file-name-localname v1))
                    (tramp-flush-file-properties v1 (tramp-file-name-localname v2)))))
            (let* ((path-index (mtp-tramp--get-cache v1 "mtp-path-index"))
                   (object-tree (mtp-tramp--get-cache v1 "mtp-object-tree"))
                   (normalized-source (mtp-tramp--normalize-path (tramp-file-name-localname v1)))
                   (normalized-dest (mtp-tramp--normalize-path (tramp-file-name-localname v2)))
                   (source-id (mtp-tramp-object-id path-index normalized-source)))
              (unless source-id
                (tramp-error v1 'file-missing "File not found" filename))
              (when (and (not ok-if-already-exists)
                         (gethash normalized-dest path-index))
                (tramp-error v1 'file-already-exists newname))
              (let* ((dest-dir (file-name-directory (directory-file-name (tramp-file-name-localname v2))))
                     (normalized-dest-dir (mtp-tramp--normalize-path dest-dir))
                     (new-name (file-name-nondirectory (directory-file-name (tramp-file-name-localname v2))))
                     (dest-parent-id nil)
                     (dest-storage-id nil))
                (cond
                 ((string= normalized-dest-dir "/")
                  (let ((device (mtp-tramp--get-cache v1 "mtp-device")))
                    (setq dest-parent-id 0
                          dest-storage-id (plist-get device :storage-id))))
                 (t
                  (let ((dest-parent-obj (mtp-tramp-resolve-path path-index object-tree normalized-dest-dir)))
                    (unless dest-parent-obj
                      (tramp-error v1 'file-error "Destination directory does not exist: %s" dest-dir))
                    (setq dest-parent-id (plist-get dest-parent-obj :id)
                          dest-storage-id (plist-get dest-parent-obj :storage-id)))))
                (with-tramp-progress-reporter
                    v1 3 (format "Renaming %s to %s" filename newname)
                  (mtp-backend-rename-file (symbol-value 'mtp-getfile-program)
                                           (symbol-value 'mtp-sendfile-program)
                                           (symbol-value 'mtp-delfile-program)
                                           source-id
                                           dest-parent-id
                                           dest-storage-id
                                           new-name))
                (mtp-tramp--refresh-cache v1)))))))
     ((or t1 t2)
      (let ((source-vec (when t1 (tramp-dissect-file-name filename)))
            (dest-vec (when t2 (tramp-dissect-file-name newname))))
        (cond
         ((and t1 (not t2))
          (with-tramp-progress-reporter
              source-vec 3 (format "Copying %s to local %s" filename newname)
            (copy-file filename newname ok-if-already-exists t))
          (delete-file filename))
         ((and (not t1) t2)
          (with-tramp-progress-reporter
              dest-vec 3 (format "Copying local %s to %s" filename newname)
            (copy-file filename newname ok-if-already-exists t))
          (delete-file filename)))))
     (t
      (tramp-run-real-handler 'rename-file (list filename newname ok-if-already-exists))))))

(defun mtp-tramp--refresh-cache (vec)
  "Rebuild object tree and path index for VEC by re-listing files.
Flushes Tramp file properties and connection cache."
  (if (mtp-tramp--module-backend-p vec)
      (tramp-flush-directory-properties vec "/")
    (with-tramp-progress-reporter vec 3 "Refreshing file cache"
      (let* ((device (mtp-tramp--get-cache vec "mtp-device"))
             (folders (mtp-backend-list-folders (symbol-value 'mtp-folders-program)))
             (files (mtp-backend-list-files (symbol-value 'mtp-files-program)))
             (objects (append folders files))
             (object-tree (mtp-tramp-build-object-tree objects)))
        (mtp-tramp--fixup-storage-ids object-tree device)
        (let* ((index-and-roots (mtp-tramp-build-path-index object-tree))
               (path-index (car index-and-roots))
               (root-objects (cadr index-and-roots)))
          (tramp-flush-directory-properties vec "/")
          (tramp-set-connection-property vec "mtp-object-tree" object-tree)
          (tramp-set-connection-property vec "mtp-path-index" path-index)
          (tramp-set-connection-property vec "mtp-root-objects" root-objects))))))

(defun mtp-tramp-handle-write-region
    (start end filename &optional append visit lockname mustbenew)
  "Like `write-region' for Tramp MTP files.
START END FILENAME APPEND VISIT LOCKNAME MUSTBENEW are handled."
  (ignore lockname mustbenew)
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (if (mtp-tramp--module-backend-p v)
        (let* ((parent-path (file-name-directory (directory-file-name localname)))
               (normalized-parent (mtp-tramp--normalize-path parent-path))
               (normalized-dest (mtp-tramp--normalize-path localname))
               (parent-id (if (string= normalized-parent "/")
                              0
                            (mtp-tramp--module-resolve v normalized-parent)))
               (tmpfile (tramp-compat-make-temp-file filename)))
          (unless parent-id
            (tramp-error v 'file-error "Parent directory does not exist: %s" parent-path))
          (when (mtp-tramp--module-resolve v normalized-dest)
            (with-tramp-progress-reporter
                v 3 (format "Deleting existing file at %s" filename)
              (mtp-backend-delete-file normalized-dest v)))
          (let ((storage-id (mtp-tramp--module-storage-id-for-parent v parent-id)))
            (unwind-protect
                (progn
                  (when (and append (file-exists-p filename))
                    (copy-file filename tmpfile 'ok)
                    (set-file-modes tmpfile (logior (or (file-modes tmpfile) 0) #o0600)))
                  (let (create-lockfiles)
                    (write-region start end tmpfile append 'no-message))
                  (with-tramp-progress-reporter
                      v 3 (format "Uploading %s to %s" tmpfile filename)
                    (mtp-backend-send-file nil tmpfile parent-id storage-id v))
                  (tramp-flush-file-properties v localname)
                  (when visit
                    (set-visited-file-modtime)
                    (set-buffer-modified-p nil))
                  (when (stringp visit)
                    (setq buffer-file-name visit)))
              (when (file-exists-p tmpfile)
                (delete-file tmpfile)))))
      (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
             (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
             (device (mtp-tramp--get-cache v "mtp-device"))
             (parent-path (file-name-directory (directory-file-name localname)))
             (normalized-parent (mtp-tramp--normalize-path parent-path))
             (normalized-dest (mtp-tramp--normalize-path localname))
             (parent-id nil)
             (storage-id nil)
             (tmpfile (tramp-compat-make-temp-file filename)))
        (cond
         ((string= normalized-parent "/")
          (setq parent-id 0
                storage-id (plist-get device :storage-id)))
         (t
          (let ((parent-obj (mtp-tramp-resolve-path path-index object-tree normalized-parent)))
            (unless parent-obj
              (tramp-error v 'file-error "Parent directory does not exist: %s" parent-path))
            (setq parent-id (plist-get parent-obj :id)
                  storage-id (plist-get parent-obj :storage-id)))))
        (let ((existing-id (gethash normalized-dest path-index)))
          (when existing-id
            (with-tramp-progress-reporter
                v 3 (format "Deleting existing file at %s" filename)
              (mtp-backend-delete-file (symbol-value 'mtp-delfile-program) existing-id))))
        (unwind-protect
            (progn
              (when (and append (file-exists-p filename))
                (copy-file filename tmpfile 'ok)
                (set-file-modes tmpfile (logior (or (file-modes tmpfile) 0) #o0600)))
              (let (create-lockfiles)
                (write-region start end tmpfile append 'no-message))
              (with-tramp-progress-reporter
                  v 3 (format "Uploading %s to %s" tmpfile filename)
                (mtp-backend-send-file (symbol-value 'mtp-sendfile-program)
                                       tmpfile
                                       parent-id
                                       storage-id))
              (mtp-tramp--refresh-cache v)
              (when visit
                (set-visited-file-modtime)
                (set-buffer-modified-p nil))
              (when (stringp visit)
                (setq buffer-file-name visit)))
          (when (file-exists-p tmpfile)
            (delete-file tmpfile)))))))


(declare-function mtp-device-register "mtp")
(declare-function mtp-detect-program "mtp")
(declare-function mtp-files-program "mtp")
(declare-function mtp-getfile-program "mtp")
(declare-function mtp-sendfile-program "mtp")
(declare-function mtp-delfile-program "mtp")
(declare-function mtp-newfolder-program "mtp")
(declare-function mtp-known-devices "mtp")
(declare-function mtp-module-storage-info "mtp-module")
(declare-function mtp-module-get-metadata "mtp-module")
(declare-function mtp-tramp--refresh-cache "mtp-tramp")

(defun mtp-tramp-maybe-open-connection (vec)
  "Open connection for VEC if not already connected.
Returns immediately if process is alive.
Detects device, builds cache, creates dummy process."
  (unless (tramp-connectable-p vec)
    (throw 'non-essential 'non-essential))
  (let ((buf (tramp-get-connection-buffer vec))
        (p (get-buffer-process (tramp-get-connection-buffer vec))))
    (unless (process-live-p p)
      (save-match-data
        (when (and p (processp p))
          (delete-process p))
        (with-tramp-progress-reporter vec 3 "Detecting MTP devices"
          (let* ((devices (mtp-backend-detect (symbol-value 'mtp-detect-program)))
                 (host (tramp-file-name-host vec))
                 (device nil))
            (unless devices
              (tramp-error vec 'file-error "No MTP devices connected"))
            (cond
             ((string-empty-p host)
              (if (= 1 (length devices))
                  (setq device (car devices))
                (let ((names (mapcar (lambda (d)
                                       (or (plist-get
                                            (alist-get (plist-get d :serial)
                                                       (symbol-value 'mtp-known-devices)
                                                       nil nil #'equal)
                                            :name)
                                           (plist-get d :model)))
                                     devices)))
                  (tramp-error vec 'file-error
                               "Multiple devices connected, specify one: %s"
                               (string-join names ", ")))))
             (t
              (setq device
                    (or (cl-find-if
                         (lambda (d)
                           (let ((known (alist-get (plist-get d :serial)
                                                   (symbol-value 'mtp-known-devices)
                                                   nil nil #'equal)))
                             (and known (equal host (plist-get known :name)))))
                         devices)
                        (cl-find-if
                         (lambda (d)
                           (or (equal host (plist-get d :model))
                               (equal host (plist-get d :serial))))
                         devices)))
              (unless device
                (tramp-error vec 'file-error "Device not found: %s" host))))
            (require 'mtp)
            (let ((device-name (mtp-device-register device)))
              (plist-put device :name device-name))
            (pcase (bound-and-true-p mtp-backend-type)
              ('module
               (let* ((bus (plist-get device :bus))
                      (devnum (plist-get device :devnum))
                      (handle (mtp-backend-open bus devnum))
                      (storage-info (mtp-module-storage-info handle))
                      (storage-id (plist-get (car storage-info) :storage-id)))
                 (tramp-message vec 3 "MTP [module]: opened device %s (bus=%d dev=%d) handle=%s"
                                (plist-get device :name) bus devnum handle)
                 (tramp-set-connection-property vec "mtp-device" device)
                 (tramp-set-connection-property vec "mtp-device-handle" handle)
                 (tramp-set-connection-property vec "mtp-storage-id" storage-id)
                 (tramp-set-connection-property vec "mtp-backend-type" 'module)
                 (tramp-set-connection-property vec "uid-string" "mtp")
                 (tramp-set-connection-property vec "gid-string" "mtp")
                 (tramp-set-connection-property vec "uid-integer" tramp-unknown-id-integer)
                 (tramp-set-connection-property vec "gid-integer" tramp-unknown-id-integer)
                 (let ((proc (make-pipe-process
                              :name (tramp-get-connection-name vec)
                              :buffer buf)))
                   (set-process-sentinel proc #'tramp-process-sentinel)
                   (tramp-set-connection-property proc "connected" t))))
              (_
               (with-tramp-progress-reporter vec 3 "Listing files on device"
                 (let* ((folders (mtp-backend-list-folders (symbol-value 'mtp-folders-program)))
                        (files (mtp-backend-list-files (symbol-value 'mtp-files-program)))
                        (objects (append folders files))
                        (object-tree (mtp-tramp-build-object-tree objects)))
                   (mtp-tramp--fixup-storage-ids object-tree device)
                   (let* ((index-and-roots (mtp-tramp-build-path-index object-tree))
                          (path-index (car index-and-roots))
                          (root-objects (cadr index-and-roots)))
                     (tramp-set-connection-property vec "mtp-device" device)
                     (tramp-set-connection-property vec "mtp-object-tree" object-tree)
                     (tramp-set-connection-property vec "mtp-path-index" path-index)
                     (tramp-set-connection-property vec "mtp-root-objects" root-objects)
                     (tramp-set-connection-property vec "mtp-backend-type" 'cli)
                     (tramp-set-connection-property vec "uid-string" "mtp")
                     (tramp-set-connection-property vec "gid-string" "mtp")
                     (tramp-set-connection-property vec "uid-integer" tramp-unknown-id-integer)
                     (tramp-set-connection-property vec "gid-integer" tramp-unknown-id-integer)
                     (let ((proc (make-pipe-process
                                  :name (tramp-get-connection-name vec)
                                  :buffer buf)))
                       (set-process-sentinel proc #'tramp-process-sentinel)
                       (tramp-set-connection-property proc "connected" t)))))))))))))

(provide 'mtp-tramp)

;;; mtp-tramp.el ends here
