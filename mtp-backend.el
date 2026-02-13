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
  "Check that PROGRAM is available on PATH.
Signal an error if not found, otherwise return nil."
  (unless (executable-find program)
    (error "Mtp.el: required program '%s' not found.  Install with: brew install libmtp"
           program)))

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

(defun mtp-backend-detect (program)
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

(defun mtp-backend-list-files (program)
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

(defun mtp-backend-list-folders (program)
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

(defun mtp-backend-get-file (program object-id local-path)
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

(defun mtp-backend-send-file (program local-path parent-id storage-id)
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

(defun mtp-backend-delete-file (program object-id)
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

(defun mtp-backend-make-directory (program name parent-id storage-id)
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

(defun mtp-backend-rename-file (get-program send-program del-program source-id dest-parent-id dest-storage-id new-name)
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

(provide 'mtp-backend)

;;; mtp-backend.el ends here
