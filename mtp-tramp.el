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

(defun mtp-tramp-handle-directory-files-and-attributes
    (directory &optional full match nosort id-format count)
  "Like `directory-files-and-attributes' for Tramp MTP files.
DIRECTORY FULL MATCH NOSORT ID-FORMAT COUNT are currently ignored."
  (ignore directory full match nosort id-format count))

(defun mtp-tramp-handle-file-attributes (filename &optional id-format)
  "Like `file-attributes' for Tramp MTP files.
FILENAME ID-FORMAT are currently ignored."
  (ignore filename id-format))

(defun mtp-tramp-handle-file-executable-p (filename)
  "Like `file-executable-p' for Tramp MTP files.
FILENAME is currently ignored."
  (ignore filename))

(defun mtp-tramp-handle-file-exists-p (filename)
  "Like `file-exists-p' for Tramp MTP files.
FILENAME is currently ignored."
  (ignore filename))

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
FILENAME is currently ignored."
  (ignore filename))

(defun mtp-tramp-handle-file-system-info (filename)
  "Like `file-system-info' for Tramp MTP files.
FILENAME is currently ignored."
  (ignore filename))

(defun mtp-tramp-handle-file-writable-p (filename)
  "Like `file-writable-p' for Tramp MTP files.
FILENAME is currently ignored."
  (ignore filename))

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

(provide 'mtp-tramp)

;;; mtp-tramp.el ends here
