;;; mtp.el --- Access MTP devices from Emacs -*- lexical-binding: t -*-

;; Copyright (C) 2025 Free Software Foundation, Inc.

;; Author: mtp.el Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; URL: https://codeberg.org/USER/mtp.el
;; Keywords: comm files hardware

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

;; mtp.el provides transparent MTP (Media Transfer Protocol) device access
;; from Emacs via Tramp integration.  It targets macOS and Linux systems
;; without GVFS where Tramp's built-in MTP support is unavailable.
;;
;; The package uses libmtp CLI tools as the backend, caches the full file
;; listing on connection open, and serves all read operations from an
;; in-memory hash table.
;;
;; Usage:
;;   (require 'mtp)
;;   M-x mtp-browse RET
;;   Open Dired at /mtp:DEVICE:/path/on/device

;;; Code:

(require 'mtp-tramp)
(require 'mtp-backend)
(require 'tramp)
(require 'cl-lib)

(defgroup mtp nil
  "Access MTP devices from Emacs."
  :group 'files
  :group 'tramp
  :prefix "mtp-")

(defcustom mtp-detect-program "mtp-detect"
  "Path to the mtp-detect program."
  :type 'string
  :group 'mtp)

(defcustom mtp-files-program "mtp-files"
  "Path to the mtp-files program."
  :type 'string
  :group 'mtp)

(defcustom mtp-folders-program "mtp-folders"
  "Path to the mtp-folders program."
  :type 'string
  :group 'mtp)

(defcustom mtp-getfile-program "mtp-getfile"
  "Path to the mtp-getfile program."
  :type 'string
  :group 'mtp)

(defcustom mtp-sendfile-program "mtp-sendfile"
  "Path to the mtp-sendfile program."
  :type 'string
  :group 'mtp)

(defcustom mtp-delfile-program "mtp-delfile"
  "Path to the mtp-delfile program."
  :type 'string
  :group 'mtp)

(defcustom mtp-newfolder-program "mtp-newfolder"
  "Path to the mtp-newfolder program."
  :type 'string
  :group 'mtp)

(defcustom mtp-known-devices nil
  "Alist of known MTP devices.
Each entry is (SERIAL . PLIST) where PLIST contains:
  :name      User-facing name (appears in Tramp paths and prompts)
  :bookmarks Per-device bookmark alist, or nil to use defaults"
  :type '(alist
          :key-type (string :tag "Serial number")
          :value-type (plist :options
                       ((:name (string :tag "Display name"))
                        (:bookmarks
                         (choice (const :tag "Use defaults" nil)
                                 (alist :key-type string
                                        :value-type string))))))
  :group 'mtp)

(defcustom mtp-default-bookmarks
  '(("Documents"   . "/Document/")
    ("Notes"       . "/Note/")
    ("Exports"     . "/EXPORT/")
    ("Inbox"       . "/INBOX/")
    ("Templates"   . "/MyStyle/")
    ("Screenshots" . "/SCREENSHOT/"))
  "Default bookmarks used when a device has no per-device bookmarks."
  :type '(alist :key-type string :value-type string)
  :group 'mtp)

(defcustom mtp-default-device nil
  "Default device to use when none is specified.
Can be a device name, serial number, or nil."
  :type '(choice (const :tag "None" nil)
                 (string :tag "Device name or serial"))
  :group 'mtp)

(mtp-backend-check-dependencies mtp-detect-program)

(defun mtp-device-register (device)
  "Register DEVICE in `mtp-known-devices' and return its name.
DEVICE is a plist with at least :serial and :model.
If serial already exists, return existing name.
Otherwise generate unique name from model (spaces to underscores),
append _2 _3 etc. on collision, add to known devices, persist."
  (let ((serial (plist-get device :serial))
        (model (plist-get device :model)))
    (unless (and serial model)
      (error "Device missing required fields :serial or :model"))
    (or (plist-get (alist-get serial mtp-known-devices nil nil #'equal) :name)
        (let* ((base-name (replace-regexp-in-string " " "_" model))
               (name base-name)
               (counter 2)
               (existing-names (mapcar (lambda (entry)
                                         (plist-get (cdr entry) :name))
                                       mtp-known-devices)))
          (while (member name existing-names)
            (setq name (format "%s_%d" base-name counter)
                  counter (1+ counter)))
          (customize-save-variable
           'mtp-known-devices
           (cons (cons serial (list :name name :bookmarks nil))
                 mtp-known-devices))
          name))))

(defun mtp-device-name (serial)
  "Return the user-facing name for device with SERIAL.
Returns nil if SERIAL is not in `mtp-known-devices'."
  (plist-get (alist-get serial mtp-known-devices nil nil #'equal) :name))

(defun mtp-resolve-device-name (name)
  "Return the serial number for device with user-facing NAME.
Returns nil if NAME is not found in `mtp-known-devices'."
  (car (cl-find-if (lambda (entry)
                     (equal name (plist-get (cdr entry) :name)))
                   mtp-known-devices)))

;;;###autoload
(defun mtp-devices ()
  "Return list of connected MTP device plists.
Each plist contains :name, :model, :manufacturer, :serial, :bus, :devnum,
:storage-id, :storage-total, and :storage-free.
Returns nil if no devices are connected."
  (mtp-backend-detect mtp-detect-program))

(defun mtp-device-connected-p (&optional device)
  "Check if DEVICE is connected.
DEVICE can be a device name, serial number, or nil.
If nil, returns non-nil if any device is connected.
Returns the device plist if connected, nil otherwise."
  (let ((devices (mtp-devices)))
    (if device
        (cl-find-if (lambda (dev)
                      (or (equal device (plist-get dev :name))
                          (equal device (plist-get dev :serial))))
                    devices)
      (and devices t))))

(defun mtp--select-device (&optional force-prompt)
  "Select an MTP device and return its plist.
With no devices connected, signal user-error.
With one device and FORCE-PROMPT nil, return it automatically.
With multiple devices or FORCE-PROMPT non-nil, prompt via `completing-read'.
Returns device plist with at least :name, :serial, and :model."
  (let ((devices (mtp-devices)))
    (cond
     ((null devices)
      (user-error "No MTP devices connected"))
     ((and (= (length devices) 1) (not force-prompt))
      (car devices))
     (t
      (let* ((choices (mapcar (lambda (dev)
                                (cons (format "%s (%s)"
                                             (plist-get dev :model)
                                             (plist-get dev :serial))
                                      dev))
                              devices))
             (choice (completing-read "Select MTP device: " choices nil t)))
        (cdr (assoc choice choices)))))))

;;;###autoload
(defun mtp-browse (&optional device path)
  "Open Dired at MTP device PATH.
DEVICE is a device plist, name, or serial.  If nil, auto-select device.
PATH defaults to \"/\".
With prefix argument, always prompt for device selection."
  (interactive "P")
  (let* ((force-prompt (and (called-interactively-p 'any) device))
         (dev (cond
               ((and device (listp device))
                (if force-prompt
                    (mtp--select-device t)
                  device))
               ((stringp device)
                (or (mtp-device-connected-p device)
                    (user-error "Device %s not connected" device)))
               (t
                (mtp--select-device force-prompt))))
         (name (mtp-device-register dev))
         (file-path (format "/mtp:%s:%s" name (or path "/"))))
    (dired file-path)))

;;;###autoload
(defun mtp-jump ()
  "Jump to a bookmarked path on an MTP device.
Selects device, shows bookmarks via `completing-read', and opens Dired.
Uses per-device :bookmarks from `mtp-known-devices', or falls back
to `mtp-default-bookmarks'."
  (interactive)
  (let* ((dev (mtp--select-device))
         (serial (plist-get dev :serial))
         (name (mtp-device-register dev))
         (device-config (alist-get serial mtp-known-devices nil nil #'equal))
         (bookmarks (or (plist-get device-config :bookmarks)
                       mtp-default-bookmarks))
         (bookmark-name (completing-read "Jump to: " (mapcar #'car bookmarks) nil t))
         (bookmark-path (alist-get bookmark-name bookmarks nil nil #'equal))
         (file-path (format "/mtp:%s:%s" name bookmark-path)))
    (dired file-path)))

(defun mtp--format-storage (free total)
  "Format storage FREE and TOTAL bytes as human-readable string.
Returns string like \"5.2 GB / 32.0 GB\" or \"N/A\" if values are nil."
  (if (and free total (> total 0))
      (let ((units '("B" "KB" "MB" "GB" "TB"))
            (div 1024.0))
        (cl-labels ((format-size (bytes)
                      (let ((size (float bytes))
                            (unit "B"))
                        (dolist (u (cdr units))
                          (when (>= size div)
                            (setq size (/ size div)
                                  unit u)))
                        (format "%.1f %s" size unit))))
          (format "%s / %s"
                  (format-size free)
                  (format-size total))))
    "N/A"))

(defvar mtp-devices-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'mtp-devices-browse)
    (define-key map (kbd "g") #'mtp-devices-refresh)
    (define-key map (kbd "d") #'mtp-devices-disconnect)
    map))

(define-derived-mode mtp-devices-mode special-mode "MTP-Devices"
  "Major mode for listing MTP devices."
  (setq-local buffer-read-only t))

(defun mtp-devices-browse ()
  "Browse device at point in device list buffer."
  (interactive)
  (let ((device (button-get (button-at (point)) 'device)))
    (unless device
      (user-error "No device at point"))
    (mtp-browse device)))

(defun mtp-devices-refresh ()
  "Refresh the device list buffer."
  (interactive)
  (unless (eq major-mode 'mtp-devices-mode)
    (user-error "Not in MTP Devices buffer"))
  (mtp-list-devices))

(defun mtp-devices-disconnect ()
  "Disconnect device at point."
  (interactive)
  (let ((device (button-get (button-at (point)) 'device)))
    (unless device
      (user-error "No device at point"))
    (mtp-disconnect (plist-get device :name))))

;;;###autoload
(defun mtp-list-devices ()
  "List all connected MTP devices in a buffer.
Shows device model, manufacturer, serial, storage, and bus information.
Press RET on a device to browse it with `mtp-browse'.
Press g to refresh the list.
Press d to disconnect a device."
  (interactive)
  (let ((buffer (get-buffer-create "*MTP Devices*"))
        (devices (mtp-devices)))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (if (null devices)
            (insert "No MTP devices connected.\n\n"
                    "Connect an MTP device via USB and press 'g' to refresh.\n")
          (insert (format "%-20s %-20s %-20s %-20s %s\n"
                          "Model" "Manufacturer" "Serial" "Storage" "Bus"))
          (insert (make-string 80 ?-) "\n")
          (dolist (device devices)
            (let* ((model (plist-get device :model))
                   (manufacturer (plist-get device :manufacturer))
                   (serial (plist-get device :serial))
                   (storage-free (plist-get device :storage-free))
                   (storage-total (plist-get device :storage-total))
                   (bus (plist-get device :bus))
                   (devnum (plist-get device :devnum))
                   (storage-str (mtp--format-storage storage-free storage-total))
                   (bus-str (format "%d,%d" bus devnum))
                   (line-start (point)))
              (insert (format "%-20s %-20s %-20s %-20s %s\n"
                              (truncate-string-to-width model 20 nil nil t)
                              (truncate-string-to-width manufacturer 20 nil nil t)
                              (truncate-string-to-width serial 20 nil nil t)
                              (truncate-string-to-width storage-str 20 nil nil t)
                              bus-str))
              (make-text-button line-start (1- (point))
                                'device device
                                'follow-link t
                                'help-echo "Press RET to browse this device"))))
        (goto-char (point-min))
        (when devices
          (forward-line 2)))
      (mtp-devices-mode))
    (switch-to-buffer buffer)))

;;;###autoload
(defun mtp-disconnect (&optional device)
  "Disconnect MTP DEVICE and flush all cached connection data.
DEVICE can be a device name, serial number, or nil.
If nil and multiple devices are connected, prompt via `completing-read'.
Already disconnected devices are handled as a no-op."
  (interactive)
  (let* ((devices (mtp-devices))
         (target-device
          (cond
           ((null device)
            (cond
             ((null devices)
              nil)
             ((= (length devices) 1)
              (car devices))
             (t
              (let* ((choices (mapcar (lambda (dev)
                                        (cons (format "%s (%s)"
                                                     (plist-get dev :model)
                                                     (plist-get dev :serial))
                                              dev))
                                      devices))
                     (choice (completing-read "Select MTP device to disconnect: " choices nil t)))
                (cdr (assoc choice choices))))))
           ((stringp device)
            (cl-find-if (lambda (dev)
                          (or (equal device (plist-get dev :name))
                              (equal device (plist-get dev :serial))))
                        devices))
           (t
            device))))
    (when target-device
      (let* ((name (or (plist-get target-device :name)
                      (mtp-device-name (plist-get target-device :serial))))
             (vec (tramp-dissect-file-name (format "/mtp:%s:/" name))))
        (when vec
          (let ((buf (tramp-get-connection-buffer vec))
                (p (get-buffer-process (tramp-get-connection-buffer vec))))
            (when (and p (processp p))
              (delete-process p))
            (tramp-flush-connection-properties vec)
            (tramp-flush-directory-properties vec "/")
            (when (buffer-live-p buf)
              (kill-buffer buf))))))))

(provide 'mtp)

;;; mtp.el ends here
