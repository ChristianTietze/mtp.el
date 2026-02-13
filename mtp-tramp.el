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
  nil)

(defun mtp-tramp-build-object-tree (objects)
  "Build object-tree hash-table from flat OBJECTS list.
Each object plist is indexed by its :id.  Returns a hash-table
mapping object-id (integer) to object plist."
  (let ((tree (make-hash-table :test 'eql)))
    (dolist (obj objects)
      (when-let ((id (plist-get obj :id)))
        (puthash id obj tree)))
    tree))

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
    (file-in-directory-p . tramp-handle-file-in-directory-p)
    (file-local-name . tramp-handle-file-local-name)
    (file-local-copy . mtp-tramp-handle-file-local-copy)
    (file-modes . tramp-handle-file-modes)
    (file-name-all-completions . mtp-tramp-handle-file-name-all-completions)
    (file-name-as-directory . tramp-handle-file-name-as-directory)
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
    (file-selinux-context . ignore)
    (file-symlink-p . tramp-handle-file-symlink-p)
    (file-system-info . mtp-tramp-handle-file-system-info)
    (file-truename . tramp-handle-file-truename)
    (file-writable-p . mtp-tramp-handle-file-writable-p)
    (find-backup-file-name . tramp-handle-find-backup-file-name)
    (insert-directory . tramp-handle-insert-directory)
    (insert-file-contents . tramp-handle-insert-file-contents)
    (load . tramp-handle-load)
    (make-auto-save-file-name . tramp-handle-make-auto-save-file-name)
    (make-directory . mtp-tramp-handle-make-directory)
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
    (unhandled-file-name-directory . tramp-handle-unhandled-file-name-directory)
    (vc-registered . ignore)
    (verify-visited-file-modtime . tramp-handle-verify-visited-file-modtime)
    (write-region . mtp-tramp-handle-write-region))
  "Alist of handler functions for Tramp MTP method.")

(defsubst mtp-tramp-file-name-p (vec-or-filename)
  "Check if VEC-OR-FILENAME is for MTP."
  (and-let* ((vec (tramp-ensure-dissected-file-name vec-or-filename))
             ((string= (tramp-file-name-method vec) mtp-tramp-method)))))

(defun mtp-tramp-file-name-handler (operation &rest args)
  "Invoke the MTP handler for OPERATION.
First arg specifies the OPERATION, second arg ARGS to pass to the OPERATION."
  (if-let* ((fn (assoc operation mtp-tramp-file-name-handler-alist)))
      (save-match-data (apply (cdr fn) args))
    (tramp-run-real-handler operation args)))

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
              _preserve-uid-gid _preserve-extended-attributes)
  "Like `copy-file' for Tramp MTP files.
FILENAME NEWNAME OK-IF-ALREADY-EXISTS KEEP-DATE are currently ignored."
  (ignore filename newname ok-if-already-exists keep-date))

(defun mtp-tramp-handle-delete-directory (directory &optional recursive trash)
  "Like `delete-directory' for Tramp MTP files.
DIRECTORY RECURSIVE TRASH are currently ignored."
  (ignore directory recursive trash))

(defun mtp-tramp-handle-delete-file (filename &optional trash)
  "Like `delete-file' for Tramp MTP files.
FILENAME TRASH are currently ignored."
  (ignore filename trash))

(defun mtp-tramp--get-cache (vec property)
  "Get connection property PROPERTY from VEC."
  (tramp-get-connection-property vec property))

(defun mtp-tramp--normalize-path (path)
  "Normalize PATH by removing trailing slashes."
  (if (and (> (length path) 1) (string-suffix-p "/" path))
      (substring path 0 -1)
    path))

(defun mtp-tramp--object-to-attributes (obj vec)
  "Convert MTP object plist OBJ to file attributes format.
VEC is the Tramp file name vector.
Returns an 11-element list as described by the `file-attributes' function."
  (let* ((type (plist-get obj :type))
         (size (plist-get obj :size))
         (mtime (plist-get obj :mtime))
         (uid (mtp-tramp--get-cache vec "uid-string"))
         (gid (mtp-tramp--get-cache vec "gid-string"))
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

(defun mtp-tramp-handle-file-attributes (filename &optional id-format)
  "Like `file-attributes' for Tramp MTP files.
FILENAME is the file name to get attributes for.
ID-FORMAT is currently ignored."
  (ignore id-format)
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
           (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
           (normalized (mtp-tramp--normalize-path localname)))
      (if (string= normalized "/")
          (list t 1 "mtp" "mtp"
                tramp-time-dont-know tramp-time-dont-know tramp-time-dont-know
                0 "drwxr-xr-x" 0 0)
        (when-let ((obj (mtp-tramp-resolve-path path-index object-tree normalized)))
          (mtp-tramp--object-to-attributes obj v))))))

(defun mtp-tramp-handle-file-exists-p (filename)
  "Like `file-exists-p' for Tramp MTP files.
FILENAME is the file name to check."
  (with-parsed-tramp-file-name filename nil
    (mtp-tramp-maybe-open-connection v)
    (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
           (normalized (mtp-tramp--normalize-path localname)))
      (or (string= normalized "/")
          (not (null (gethash normalized path-index)))))))

(defun mtp-tramp-handle-directory-files-and-attributes
    (directory &optional full match nosort id-format count)
  "Like `directory-files-and-attributes' for Tramp MTP files.
DIRECTORY is the directory to list.
FULL, MATCH, NOSORT, ID-FORMAT, COUNT are optional parameters."
  (ignore id-format)
  (with-parsed-tramp-file-name directory nil
    (mtp-tramp-maybe-open-connection v)
    (let* ((path-index (mtp-tramp--get-cache v "mtp-path-index"))
           (object-tree (mtp-tramp--get-cache v "mtp-object-tree"))
           (normalized (mtp-tramp--normalize-path localname))
           (children (mtp-tramp-children object-tree path-index normalized))
           (result '()))
      (when children
        (dolist (child children)
          (let* ((name (plist-get child :name))
                 (attrs (mtp-tramp--object-to-attributes child v)))
            (when (or (not match) (string-match-p match name))
              (push (cons (if full (concat directory name) name) attrs) result)))))
      (let* ((dir-attrs (if (string= normalized "/")
                            (list t 1 "mtp" "mtp"
                                  tramp-time-dont-know tramp-time-dont-know tramp-time-dont-know
                                  0 "drwxr-xr-x" 0 0)
                          (when-let ((dir-obj (mtp-tramp-resolve-path path-index object-tree normalized)))
                            (mtp-tramp--object-to-attributes dir-obj v))))
             (parent-attrs (if (string= normalized "/")
                               dir-attrs
                             (let ((parent-path (file-name-directory (directory-file-name normalized))))
                               (when-let ((parent-obj (mtp-tramp-resolve-path path-index object-tree parent-path)))
                                 (mtp-tramp--object-to-attributes parent-obj v))))))
        (when dir-attrs
          (push (cons (if full (concat directory ".") ".") dir-attrs) result))
        (when parent-attrs
          (push (cons (if full (concat directory "..") "..") parent-attrs) result)))
      (unless nosort
        (setq result (sort result (lambda (a b) (string< (car a) (car b))))))
      (when (and count (> count 0))
        (setq result (seq-take result count)))
      result)))

(defun mtp-tramp-handle-file-executable-p (filename)
  "Like `file-executable-p' for Tramp MTP files.
MTP files are never executable.
FILENAME is currently ignored for correctness."
  (with-parsed-tramp-file-name filename nil
    (ignore v localname)
    nil))

(defun mtp-tramp-handle-file-local-copy (filename)
  "Like `file-local-copy' for Tramp MTP files.
FILENAME is currently ignored."
  (ignore filename))

(defun mtp-tramp-handle-file-name-all-completions (filename directory)
  "Like `file-name-all-completions' for Tramp MTP files.
FILENAME DIRECTORY are currently ignored."
  (ignore filename directory))

(defun mtp-tramp-handle-file-readable-p (filename)
  "Like `file-readable-p' for Tramp MTP files.
FILENAME is the file name to check."
  (mtp-tramp-handle-file-exists-p filename))

(defun mtp-tramp-handle-file-system-info (filename)
  "Like `file-system-info' for Tramp MTP files.
FILENAME is currently ignored."
  (ignore filename))

(defun mtp-tramp-handle-file-writable-p (filename)
  "Like `file-writable-p' for Tramp MTP files.
All MTP files are considered writable.
FILENAME is parsed for correctness."
  (with-parsed-tramp-file-name filename nil
    (ignore v localname)
    t))

(defun mtp-tramp-handle-make-directory (dir &optional parents)
  "Like `make-directory' for Tramp MTP files.
DIR PARENTS are currently ignored."
  (ignore dir parents))

(defun mtp-tramp-handle-rename-file
    (filename newname &optional ok-if-already-exists)
  "Like `rename-file' for Tramp MTP files.
FILENAME NEWNAME OK-IF-ALREADY-EXISTS are currently ignored."
  (ignore filename newname ok-if-already-exists))

(defun mtp-tramp-handle-write-region
    (start end filename &optional append visit lockname mustbenew)
  "Like `write-region' for Tramp MTP files.
START END FILENAME APPEND VISIT LOCKNAME MUSTBENEW are currently ignored."
  (ignore start end filename append visit lockname mustbenew))

(declare-function mtp-device-register "mtp")
(declare-function mtp-detect-program "mtp")
(declare-function mtp-files-program "mtp")
(declare-function mtp-known-devices "mtp")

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
            (with-tramp-progress-reporter vec 3 "Listing files on device"
              (let* ((objects (mtp-backend-list-files (symbol-value 'mtp-files-program)))
                     (object-tree (mtp-tramp-build-object-tree objects))
                     (index-and-roots (mtp-tramp-build-path-index object-tree))
                     (path-index (car index-and-roots))
                     (root-objects (cadr index-and-roots)))
                (tramp-set-connection-property vec "mtp-device" device)
                (tramp-set-connection-property vec "mtp-object-tree" object-tree)
                (tramp-set-connection-property vec "mtp-path-index" path-index)
                (tramp-set-connection-property vec "mtp-root-objects" root-objects)
                (tramp-set-connection-property vec "uid-string" "mtp")
                (tramp-set-connection-property vec "gid-string" "mtp")
                (let ((proc (make-pipe-process
                             :name (tramp-get-connection-name vec)
                             :buffer buf)))
                  (set-process-sentinel proc #'tramp-process-sentinel)
                  (tramp-set-connection-property proc "connected" t))))))))))

(provide 'mtp-tramp)

;;; mtp-tramp.el ends here
