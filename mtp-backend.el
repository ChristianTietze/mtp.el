;;; mtp-backend.el --- MTP backend abstraction -*- lexical-binding: t -*-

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

;; Backend abstraction for MTP device access.

;;; Code:

(require 'cl-lib)
(require 'tramp)

(declare-function mtp-module-detect "mtp-module")
(declare-function mtp-module-open "mtp-module")
(declare-function mtp-module-close "mtp-module")
(declare-function mtp-module-list-dir "mtp-module")
(declare-function mtp-module-resolve-path "mtp-module")
(declare-function mtp-module-get-file "mtp-module")
(declare-function mtp-module-send-file "mtp-module")
(declare-function mtp-module-delete "mtp-module")
(declare-function mtp-module-mkdir "mtp-module")
(declare-function mtp-module-move "mtp-module")
(declare-function mtp-module-rename "mtp-module")
(declare-function mtp-module-backend-info "mtp-module")

(require 'mtp-module nil t)

(defvar mtp-backend-type
  (if (fboundp 'mtp-module-backend-info) 'module 'cli)
  "Current MTP backend type: \\='module or \\='cli.
Set at load time based on mtp-module availability.
Can be overridden via dynamic binding for testing.")

(defun mtp-backend--dispatch-log (vec operation backend &rest args)
  "Log dispatch call via tramp-message at verbosity 3.
VEC is the Tramp connection vector (may be nil).
OPERATION is the operation name (string).
BACKEND is \\='module or \\='cli.
ARGS are additional arguments to log."
  (when vec
    (apply #'tramp-message vec 3
           (format "MTP dispatch [%s] %s" backend operation)
           args)))

(defun mtp-backend--check-error (exit-code stderr-string program)
  "Check EXIT-CODE and STDERR-STRING for errors and signal appropriately.
PROGRAM is the program name for error messages.
Signals file-error with specific messages for:
- Device disconnection (when stderr contains disconnection indicators)
- Session lock (when stderr indicates device is busy)
- Storage full (when stderr indicates insufficient space)
- Generic errors (for other non-zero exits)"
  (when (not (zerop exit-code))
    (let ((stderr-trim (string-trim stderr-string)))
      (cond
       ((string-match-p (rx (or "No raw devices found"
                                "Unable to open raw device"
                                "PTP_ERROR_IO"
                                "LIBMTP_Open_Raw_Device_Uncached"
                                "no MTP device found"))
                        stderr-trim)
        (signal 'file-error
                (list (format "MTP device disconnected: %s" stderr-trim))))
       ((string-match-p (rx (or "LIBMTP PANIC"
                                "Device is busy"
                                "could not claim"))
                        stderr-trim)
        (signal 'file-error
                (list "MTP device is in use by another application. Close OpenMTP or Android File Transfer and try again.")))
       ((string-match-p (rx (or "Could not send file"
                                "no space"
                                "storage full"
                                "insufficient space"))
                        stderr-trim)
        (signal 'file-error
                (list (format "MTP device storage full. Free up space and try again: %s" stderr-trim))))
       (t
        (signal 'file-error
                (list (format "%s exited with code %d: %s"
                              program exit-code stderr-trim))))))))

(defun mtp-backend-check-dependencies (program)
  "Check that either module or CLI backend is available.
PROGRAM is the path to mtp-detect (checked in CLI mode).
Signal an error if neither backend is available, otherwise return nil."
  (pcase mtp-backend-type
    ('module
     nil)
    ('cli
     (unless (executable-find program)
       (error "Mtp.el: required program '%s' not found.  Install with: brew install libmtp"
              program)))))

(defun mtp--split-detect-blocks (output)
  "Split mtp-detect OUTPUT into individual device block strings.
Returns a list of strings, one per device section."
  (let ((blocks '())
        (positions '()))
    (with-temp-buffer
      (insert output)
      (goto-char (point-min))
      (while (re-search-forward (rx bol "USB low-level info" (* not-newline) eol) nil t)
        (push (match-beginning 0) positions))
      (setq positions (nreverse positions))
      (let ((pairs (cl-loop for pos in positions
                            for next in (append (cdr positions) (list (point-max)))
                            collect (cons pos next))))
        (dolist (pair pairs)
          (push (buffer-substring-no-properties (car pair) (cdr pair)) blocks))))
    (nreverse blocks)))

(defun mtp--parse-detect-device (block)
  "Parse a single device BLOCK string into a device plist.
Returns nil if required fields are missing."
  (let ((manufacturer nil)
        (model nil)
        (serial nil)
        (bus 0)
        (devnum 0)
        (storage-id nil)
        (storage-total nil)
        (storage-free nil))
    (with-temp-buffer
      (insert block)
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "Bus location: " (group (+ digit))) nil t)
        (setq bus (string-to-number (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "Device number: " (group (+ digit))) nil t)
        (setq devnum (string-to-number (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "Manufacturer: " (group (+ not-newline))) nil t)
        (setq manufacturer (string-trim (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "Model: " (group (+ not-newline))) nil t)
        (setq model (string-trim (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "Serial number: " (group (+ not-newline))) nil t)
        (setq serial (string-trim (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "StorageID: 0x" (group (+ xdigit))) nil t)
        (setq storage-id (string-to-number (match-string 1) 16)))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "MaxCapacity: " (group (+ digit))) nil t)
        (setq storage-total (string-to-number (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (+ space) "FreeSpaceInBytes: " (group (+ digit))) nil t)
        (setq storage-free (string-to-number (match-string 1)))))
    (when (and manufacturer model serial)
      (list :manufacturer manufacturer
            :model model
            :name (replace-regexp-in-string " " "_" model)
            :serial serial
            :bus bus
            :devnum devnum
            :storage-id storage-id
            :storage-total storage-total
            :storage-free storage-free))))

(defun mtp-backend-detect-cli (program)
  "Call PROGRAM to detect MTP devices and return list of device plists.
Each plist contains :name, :model, :manufacturer, :serial, :bus, :devnum,
:storage-id, :storage-total, and :storage-free.
Returns nil if no devices are connected.
Signals file-error if the program exits with non-zero status."
  (let ((stderr-file (make-temp-file "mtp-detect-stderr")))
    (unwind-protect
        (with-temp-buffer
          (let ((exit-code (call-process program nil
                                         (list (current-buffer) stderr-file)
                                         nil)))
            (let ((stderr-contents
                   (with-temp-buffer
                     (insert-file-contents stderr-file)
                     (buffer-string))))
              (mtp-backend--check-error exit-code stderr-contents program))
            (let* ((output (buffer-string))
                   (blocks (mtp--split-detect-blocks output))
                   (devices (delq nil (mapcar #'mtp--parse-detect-device blocks))))
              devices)))
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp--split-files-blocks (output)
  "Split mtp-files OUTPUT into individual object block strings.
Returns a list of strings, one per object section."
  (let ((blocks '())
        (current-block nil)
        (in-object nil))
    (with-temp-buffer
      (insert output)
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (buffer-substring-no-properties
                     (line-beginning-position) (line-end-position))))
          (cond
           ((string-match (rx bol "File ID: " (+ digit)) line)
            (when current-block
              (push (string-join (reverse current-block) "\n") blocks))
            (setq current-block (list line)
                  in-object t))
           ((and in-object (string-match (rx bol (* space) (not (any space))) line))
            (push line current-block))
           ((and in-object (string-match (rx bol (* space) eol) line))
            nil)))
        (forward-line 1))
      (when current-block
        (push (string-join (reverse current-block) "\n") blocks)))
    (reverse blocks)))

(defun mtp--parse-files-object (block)
  "Parse a single object BLOCK string into an object plist.
Returns nil if required fields (File ID or Filename) are missing."
  (let ((id nil)
        (name nil)
        (size 0)
        (type 'file)
        (parent-id 0)
        (storage-id 0)
        (mtime 0))
    (with-temp-buffer
      (insert block)
      (goto-char (point-min))
      (when (re-search-forward (rx bol "File ID: " (group (+ digit))) nil t)
        (setq id (string-to-number (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (* space) "Filename: " (group (+ not-newline))) nil t)
        (setq name (match-string 1)))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (* space) "File size " (group (+ digit))) nil t)
        (setq size (string-to-number (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (* space) "Parent ID: " (group (+ digit))) nil t)
        (setq parent-id (string-to-number (match-string 1))))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (* space) "Storage ID: 0x" (group (+ xdigit))) nil t)
        (setq storage-id (string-to-number (match-string 1) 16)))
      (goto-char (point-min))
      (when (re-search-forward (rx bol (* space) "Filetype: " (group (+ not-newline))) nil t)
        (let ((filetype (match-string 1)))
          (setq type (if (string-equal filetype "FOLDER") 'dir 'file)))))
    (when (and id name)
      (list :id id
            :name name
            :size size
            :type type
            :parent-id parent-id
            :storage-id storage-id
            :mtime mtime))))

(defun mtp-backend-list-files-cli (program)
  "Call PROGRAM to list files on MTP device and return object plists.
Each plist contains :id, :name, :size, :type, :parent-id,
:storage-id, and :mtime.
Returns nil if no files are present on device.
Signals file-error if the program exits with non-zero status."
  (let ((stderr-file (make-temp-file "mtp-files-stderr")))
    (unwind-protect
        (with-temp-buffer
          (let ((exit-code (call-process program nil
                                         (list (current-buffer) stderr-file)
                                         nil)))
            (let ((stderr-contents
                   (with-temp-buffer
                     (insert-file-contents stderr-file)
                     (buffer-string))))
              (mtp-backend--check-error exit-code stderr-contents program))
            (let* ((output (buffer-string))
                   (blocks (mtp--split-files-blocks output))
                   (objects (delq nil (mapcar #'mtp--parse-files-object blocks))))
              objects)))
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp-backend-list-folders-cli (program)
  "Call PROGRAM to list folders on MTP device and return object plists.
Each plist contains :id, :name, :size, :type, :parent-id,
:storage-id, and :mtime.
Returns nil if no folders are present on device.
Signals file-error if the program exits with non-zero status."
  (let ((stderr-file (make-temp-file "mtp-folders-stderr")))
    (unwind-protect
        (with-temp-buffer
          (let ((exit-code (call-process program nil
                                         (list (current-buffer) stderr-file)
                                         nil)))
            (let ((stderr-contents
                   (with-temp-buffer
                     (insert-file-contents stderr-file)
                     (buffer-string))))
              (mtp-backend--check-error exit-code stderr-contents program))
            (mtp--parse-folders-output (buffer-string))))
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp--parse-folders-output (output)
  "Parse complete mtp-folders OUTPUT into a list of folder plists.
Each plist contains :id, :name, :size, :type, :parent-id,
:storage-id, and :mtime."
  (let ((folders '())
        (parent-stack '((0 . 0))))
    (with-temp-buffer
      (insert output)
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (buffer-substring-no-properties
                     (line-beginning-position) (line-end-position))))
          (when (string-match
                 (rx bol (group (+ digit)) "\t" (group (* " ")) (group (+ not-newline)))
                 line)
            (let* ((id (string-to-number (match-string 1 line)))
                   (indent (length (match-string 2 line)))
                   (name (match-string 3 line))
                   (depth (/ indent 2))
                   (parent-id
                    (progn
                      (while (and parent-stack
                                  (> (caar parent-stack) depth))
                        (pop parent-stack))
                      (cdar parent-stack))))
              (push (cons (1+ depth) id) parent-stack)
              (push (list :id id
                          :name name
                          :size 0
                          :type 'dir
                          :parent-id parent-id
                          :storage-id 0
                          :mtime 0)
                    folders))))
        (forward-line 1)))
    (nreverse folders)))

(defun mtp-backend-get-file-cli (program object-id local-path)
  "Download file with OBJECT-ID to LOCAL-PATH using PROGRAM.
PROGRAM is the path to mtp-getfile executable.
OBJECT-ID is an integer object handle.
LOCAL-PATH is the destination file path (absolute).
Returns LOCAL-PATH on success.
Signals file-error with stderr contents if program exits non-zero."
  (let ((stderr-file (make-temp-file "mtp-getfile-stderr")))
    (unwind-protect
        (let ((exit-code (call-process program nil
                                       (list nil stderr-file)
                                       nil
                                       (number-to-string object-id)
                                       local-path)))
          (let ((stderr-contents
                 (with-temp-buffer
                   (insert-file-contents stderr-file)
                   (buffer-string))))
            (mtp-backend--check-error exit-code stderr-contents program))
          local-path)
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp-backend-send-file-cli (program local-path parent-id storage-id)
  "Upload LOCAL-PATH to MTP device under PARENT-ID in STORAGE-ID using PROGRAM.
PROGRAM is the path to mtp-sendfile executable.
LOCAL-PATH is the source file path (absolute).
PARENT-ID is the integer object handle of the parent directory (or 0 for root).
STORAGE-ID is the integer storage area identifier.
Returns t on success.
Signals file-error with stderr contents if program exits non-zero."
  (let ((stderr-file (make-temp-file "mtp-sendfile-stderr")))
    (unwind-protect
        (let ((exit-code (call-process program nil
                                       (list nil stderr-file)
                                       nil
                                       local-path
                                       (number-to-string parent-id)
                                       (number-to-string storage-id))))
          (let ((stderr-contents
                 (with-temp-buffer
                   (insert-file-contents stderr-file)
                   (buffer-string))))
            (mtp-backend--check-error exit-code stderr-contents program))
          t)
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp-backend-delete-file-cli (program object-id)
  "Delete file with OBJECT-ID from MTP device using PROGRAM.
PROGRAM is the path to mtp-delfile executable.
OBJECT-ID is an integer object handle.
Returns t on success.
Signals file-error with stderr contents if program exits non-zero."
  (let ((stderr-file (make-temp-file "mtp-delfile-stderr")))
    (unwind-protect
        (let ((exit-code (call-process program nil
                                       (list nil stderr-file)
                                       nil
                                       "-n"
                                       (number-to-string object-id))))
          (let ((stderr-contents
                 (with-temp-buffer
                   (insert-file-contents stderr-file)
                   (buffer-string))))
            (mtp-backend--check-error exit-code stderr-contents program))
          t)
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp-backend-make-directory-cli (program name parent-id storage-id)
  "Create directory NAME on MTP device using PROGRAM.
PROGRAM is the path to mtp-newfolder executable.
NAME is the directory name to create.
PARENT-ID is the integer object handle of the parent directory (or 0 for root).
STORAGE-ID is the integer storage area identifier.
Returns t on success.
Signals file-error with stderr contents if program exits non-zero."
  (let ((stderr-file (make-temp-file "mtp-newfolder-stderr")))
    (unwind-protect
        (let ((exit-code (call-process program nil
                                       (list nil stderr-file)
                                       nil
                                       name
                                       (number-to-string parent-id)
                                       (number-to-string storage-id))))
          (let ((stderr-contents
                 (with-temp-buffer
                   (insert-file-contents stderr-file)
                   (buffer-string))))
            (mtp-backend--check-error exit-code stderr-contents program))
          t)
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

(defun mtp-backend-rename-file-cli (get-program send-program del-program source-id dest-parent-id dest-storage-id new-name)
  "Rename file with SOURCE-ID to NEW-NAME on MTP device.
GET-PROGRAM is the path to mtp-getfile executable.
SEND-PROGRAM is the path to mtp-sendfile executable.
DEL-PROGRAM is the path to mtp-delfile executable.
SOURCE-ID is the integer object handle of the file to rename.
DEST-PARENT-ID is the integer object handle of the destination parent directory.
DEST-STORAGE-ID is the integer storage area identifier for the destination.
NEW-NAME is the new filename (not a path).
Returns t on success.
Signals file-error if any operation fails.
Implementation uses copy+delete since MoveObject is unsupported."
  (let ((temp-dir (make-temp-file "mtp-rename" t)))
    (unwind-protect
        (let ((local-path (expand-file-name new-name temp-dir)))
          (mtp-backend-get-file get-program source-id local-path)
          (mtp-backend-send-file send-program local-path dest-parent-id dest-storage-id)
          (mtp-backend-delete-file del-program source-id)
          t)
      (when (file-exists-p temp-dir)
        (delete-directory temp-dir t)))))

(defun mtp-backend-detect (program)
  "Detect MTP devices using the active backend.
PROGRAM is the path to mtp-detect (used in CLI mode).
Returns list of device plists with :name, :model, :manufacturer, :serial,
:bus, :devnum, :storage-id, :storage-total, :storage-free."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log nil "detect" 'module)
     (mtp-module-detect))
    ('cli
     (mtp-backend--dispatch-log nil "detect" 'cli program)
     (mtp-backend-detect-cli program))))

(defun mtp-backend-list-files (program)
  "List files on MTP device using the active backend.
PROGRAM is the path to mtp-files (used in CLI mode).
Module path is N/A (returns nil).
Returns list of object plists."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log nil "list-files" 'module)
     nil)
    ('cli
     (mtp-backend--dispatch-log nil "list-files" 'cli program)
     (mtp-backend-list-files-cli program))))

(defun mtp-backend-list-folders (program)
  "List folders on MTP device using the active backend.
PROGRAM is the path to mtp-folders (used in CLI mode).
Module path is N/A (returns nil).
Returns list of folder plists."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log nil "list-folders" 'module)
     nil)
    ('cli
     (mtp-backend--dispatch-log nil "list-folders" 'cli program)
     (mtp-backend-list-folders-cli program))))

(defun mtp-backend-get-file (program object-id local-path &optional vec)
  "Download file with OBJECT-ID to LOCAL-PATH using the active backend.
PROGRAM is the path to mtp-getfile (used in CLI mode).
OBJECT-ID is an integer object handle.
LOCAL-PATH is the destination file path (absolute).
VEC is optional Tramp connection vector (used in module mode).
Returns LOCAL-PATH on success."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "get-file" 'module object-id local-path)
     (let ((handle (and vec (tramp-get-connection-property vec "mtp-device-handle" nil))))
       (if handle
           (mtp-module-get-file handle object-id local-path)
         (error "MTP module: no device handle in connection properties"))))
    ('cli
     (mtp-backend--dispatch-log vec "get-file" 'cli program object-id local-path)
     (mtp-backend-get-file-cli program object-id local-path))))

(defun mtp-backend-send-file (program local-path parent-id storage-id &optional vec)
  "Upload LOCAL-PATH to MTP device using the active backend.
PROGRAM is the path to mtp-sendfile (used in CLI mode).
LOCAL-PATH is the source file path (absolute).
PARENT-ID is the integer object handle of the parent directory.
STORAGE-ID is the integer storage area identifier.
VEC is optional Tramp connection vector (used in module mode).
Returns t on success."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "send-file" 'module local-path parent-id storage-id)
     (let ((handle (and vec (tramp-get-connection-property vec "mtp-device-handle" nil))))
       (if handle
           (let ((filename (file-name-nondirectory local-path)))
             (mtp-module-send-file handle local-path parent-id storage-id filename))
         (error "MTP module: no device handle in connection properties"))))
    ('cli
     (mtp-backend--dispatch-log vec "send-file" 'cli program local-path parent-id storage-id)
     (mtp-backend-send-file-cli program local-path parent-id storage-id))))

(defun mtp-backend-delete-file (program object-id &optional vec)
  "Delete file with OBJECT-ID from MTP device using the active backend.
PROGRAM is the path to mtp-delfile (used in CLI mode).
OBJECT-ID is an integer object handle.
VEC is optional Tramp connection vector (used in module mode).
Returns t on success."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "delete-file" 'module object-id)
     (let ((handle (and vec (tramp-get-connection-property vec "mtp-device-handle" nil))))
       (if handle
           (mtp-module-delete handle object-id)
         (error "MTP module: no device handle in connection properties"))))
    ('cli
     (mtp-backend--dispatch-log vec "delete-file" 'cli program object-id)
     (mtp-backend-delete-file-cli program object-id))))

(defun mtp-backend-make-directory (program name parent-id storage-id &optional vec)
  "Create directory NAME on MTP device using the active backend.
PROGRAM is the path to mtp-newfolder (used in CLI mode).
NAME is the directory name to create.
PARENT-ID is the integer object handle of the parent directory.
STORAGE-ID is the integer storage area identifier.
VEC is optional Tramp connection vector (used in module mode).
Returns t on success."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "make-directory" 'module name parent-id storage-id)
     (let ((handle (and vec (tramp-get-connection-property vec "mtp-device-handle" nil))))
       (if handle
           (mtp-module-mkdir handle name parent-id storage-id)
         (error "MTP module: no device handle in connection properties"))))
    ('cli
     (mtp-backend--dispatch-log vec "make-directory" 'cli program name parent-id storage-id)
     (mtp-backend-make-directory-cli program name parent-id storage-id))))

(defun mtp-backend--rename-file-module (handle source-id dest-parent-id dest-storage-id new-name vec source-parent-id)
  "Three-tier rename strategy for module backend.
HANDLE is the device handle.
SOURCE-ID is the object handle of the file to rename.
DEST-PARENT-ID is the destination parent object handle.
DEST-STORAGE-ID is the destination storage identifier.
NEW-NAME is the new filename.
VEC is the Tramp connection vector (for logging).
SOURCE-PARENT-ID is the source parent object-id (for same-dir check).
Tries (1) MoveObject, (2) SetObjectPropValue (same-dir only), (3) copy+delete."
  (condition-case err
      (progn
        (when vec (tramp-message vec 3 "MTP rename: trying MoveObject"))
        (mtp-module-move handle source-id dest-parent-id dest-storage-id)
        (when vec (tramp-message vec 3 "MTP rename: MoveObject succeeded"))
        t)
    (file-error
     (if (and (stringp (cadr err))
              (string-match-p "MoveObject" (cadr err)))
         (condition-case _err2
             (if (and source-parent-id (= source-parent-id dest-parent-id))
                 (progn
                   (when vec (tramp-message vec 3 "MTP rename: MoveObject unsupported, trying SetObjectPropValue"))
                   (mtp-module-rename handle source-id new-name)
                   (when vec (tramp-message vec 3 "MTP rename: SetObjectPropValue succeeded"))
                   t)
               (progn
                 (when vec (tramp-message vec 3 "MTP rename: MoveObject unsupported, cross-directory, fallback to copy+delete"))
                 (mtp-backend--rename-file-copy-delete handle source-id dest-parent-id dest-storage-id new-name vec)))
           (file-error
            (when vec (tramp-message vec 3 "MTP rename: fallback to copy+delete"))
            (mtp-backend--rename-file-copy-delete handle source-id dest-parent-id dest-storage-id new-name vec)))
       (signal (car err) (cdr err))))))

(defun mtp-backend--rename-file-copy-delete (handle source-id dest-parent-id dest-storage-id new-name _vec)
  "Copy+delete fallback for module rename.
HANDLE is the device handle.
SOURCE-ID is the object handle of the file to rename.
DEST-PARENT-ID is the destination parent object handle.
DEST-STORAGE-ID is the destination storage identifier.
NEW-NAME is the new filename.
_VEC is the Tramp connection vector (for logging, currently unused)."
  (let ((temp-dir (make-temp-file "mtp-rename" t)))
    (unwind-protect
        (let ((local-path (expand-file-name new-name temp-dir)))
          (mtp-module-get-file handle source-id local-path)
          (mtp-module-send-file handle local-path dest-parent-id dest-storage-id new-name)
          (mtp-module-delete handle source-id)
          t)
      (when (file-exists-p temp-dir)
        (delete-directory temp-dir t)))))

(defun mtp-backend-rename-file (get-program send-program del-program source-id dest-parent-id dest-storage-id new-name &optional vec source-parent-id)
  "Rename file with SOURCE-ID to NEW-NAME on MTP device.
GET-PROGRAM is the path to mtp-getfile (used in CLI mode).
SEND-PROGRAM is the path to mtp-sendfile (used in CLI mode).
DEL-PROGRAM is the path to mtp-delfile (used in CLI mode).
SOURCE-ID is the integer object handle of the file to rename.
DEST-PARENT-ID is the destination parent directory object handle.
DEST-STORAGE-ID is the destination storage area identifier.
NEW-NAME is the new filename (not a path).
VEC is optional Tramp connection vector (used in module mode).
SOURCE-PARENT-ID is the source parent object-id (module mode, same-dir check).
Returns t on success."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "rename-file" 'module source-id new-name)
     (let ((handle (and vec (tramp-get-connection-property vec "mtp-device-handle" nil))))
       (if handle
           (mtp-backend--rename-file-module handle source-id dest-parent-id dest-storage-id new-name vec source-parent-id)
         (error "MTP module: no device handle in connection properties"))))
    ('cli
     (mtp-backend--dispatch-log vec "rename-file" 'cli source-id new-name)
     (mtp-backend-rename-file-cli get-program send-program del-program source-id dest-parent-id dest-storage-id new-name))))

(defun mtp-backend-info ()
  "Return diagnostic plist for the active backend.
Module backend: (:type module :libmtp-version VERSION :module-api-version N).
CLI backend: (:type cli :programs (:mtp-detect PATH ...))."
  (pcase mtp-backend-type
    ('module
     (if (fboundp 'mtp-module-backend-info)
         (mtp-module-backend-info)
       (list :type 'module)))
    ('cli
     (list :type 'cli
           :programs (list :mtp-detect (executable-find "mtp-detect")
                           :mtp-files (executable-find "mtp-files")
                           :mtp-folders (executable-find "mtp-folders")
                           :mtp-getfile (executable-find "mtp-getfile")
                           :mtp-sendfile (executable-find "mtp-sendfile")
                           :mtp-delfile (executable-find "mtp-delfile")
                           :mtp-newfolder (executable-find "mtp-newfolder"))))))

(defun mtp-backend-open (bus devnum)
  "Open connection to MTP device using the active backend.
BUS is the USB bus number.
DEVNUM is the USB device number.
Returns device handle (user-ptr) in module mode, nil in CLI mode."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log nil "open" 'module bus devnum)
     (mtp-module-open bus devnum))
    ('cli
     (mtp-backend--dispatch-log nil "open" 'cli bus devnum)
     nil)))

(defun mtp-backend-close (handle)
  "Close connection to MTP device using the active backend.
HANDLE is the device handle (used in module mode).
Returns nil."
  (pcase mtp-backend-type
    ('module
     (when handle
       (mtp-backend--dispatch-log nil "close" 'module)
       (mtp-module-close handle)))
    ('cli
     (mtp-backend--dispatch-log nil "close" 'cli)
     nil)))

(defun mtp-backend-list-dir (handle object-id &optional vec)
  "List directory contents at OBJECT-ID using the active backend.
HANDLE is the device handle (used in module mode).
OBJECT-ID is the object handle of the directory to list.
VEC is optional Tramp connection vector (for logging).
Returns list of object plists in module mode, nil in CLI mode."
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "list-dir" 'module object-id)
     (if handle
         (mtp-module-list-dir handle object-id)
       (error "MTP module: no device handle")))
    ('cli
     (mtp-backend--dispatch-log vec "list-dir" 'cli object-id)
     nil)))

(defun mtp-backend-resolve-path (handle path storage-id &optional vec)
  "Resolve PATH to object-id using the active backend.
HANDLE is the device handle (used in module mode).
PATH is the absolute path string to resolve.
STORAGE-ID is the storage area identifier.
VEC is optional Tramp connection vector (for logging).
Returns object-id in module mode, nil in CLI mode."
  (unless (string-prefix-p "/" path)
    (error "MTP resolve-path: expected absolute path, got %S" path))
  (pcase mtp-backend-type
    ('module
     (mtp-backend--dispatch-log vec "resolve-path" 'module path storage-id)
     (if handle
         (mtp-module-resolve-path handle path storage-id)
       (error "MTP module: no device handle")))
    ('cli
     (mtp-backend--dispatch-log vec "resolve-path" 'cli path storage-id)
     nil)))

(provide 'mtp-backend)

;;; mtp-backend.el ends here
