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

(provide 'mtp)

;;; mtp.el ends here
