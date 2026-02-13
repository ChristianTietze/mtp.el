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

(defun mtp-backend-check-dependencies (program)
  "Check that PROGRAM is available on PATH.
Signal an error if not found, otherwise return nil."
  (unless (executable-find program)
    (error "Mtp.el: required program '%s' not found.  Install with: brew install libmtp"
           program)))

(provide 'mtp-backend)

;;; mtp-backend.el ends here
