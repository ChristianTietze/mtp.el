;;; mtp-module.el --- Dynamic module loader for mtp.el -*- lexical-binding: t -*-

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

;; Loader shim for the mtp-module dynamic module.
;; Locates the compiled module alongside this file and loads it via
;; `module-load'.  On failure, logs the path attempted and the error
;; message so that `(require 'mtp-module nil t)' returns nil gracefully.

;;; Code:

(unless (fboundp 'mtp-module-backend-info)
  (let* ((dir (file-name-directory (or load-file-name buffer-file-name)))
         (suffix (or module-file-suffix ".so"))
         (path (expand-file-name (concat "mtp-module" suffix) dir)))
    (if (file-exists-p path)
        (condition-case err
            (module-load path)
          (error
           (message "mtp-module: failed to load %s: %s" path (error-message-string err))))
      (message "mtp-module: compiled module not found at %s" path))))

(with-eval-after-load 'mtp-module
  (when (and (fboundp 'mtp-module-debug-level)
             (boundp 'mtp-module-debug-level)
             (> mtp-module-debug-level 0))
    (mtp-module-debug-level mtp-module-debug-level)))

(provide 'mtp-module)

;;; mtp-module.el ends here
