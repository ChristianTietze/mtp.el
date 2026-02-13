;;; mtp-test.el --- Tests for mtp.el -*- lexical-binding: t -*-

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

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'mtp-backend)

(ert-deftest mtp-test-check-deps-missing ()
  (cl-letf (((symbol-function 'executable-find)
             (lambda (_prog) nil)))
    (should-error
     (mtp-backend-check-dependencies "mtp-detect")
     :type 'error)
    (condition-case err
        (mtp-backend-check-dependencies "mtp-detect")
      (error
       (let ((msg (error-message-string err)))
         (should (string-match-p "required program .mtp-detect. not found" msg))
         (should (string-match-p "brew install libmtp" msg)))))))

(ert-deftest mtp-test-check-deps-missing-custom-program ()
  (cl-letf (((symbol-function 'executable-find)
             (lambda (_prog) nil)))
    (condition-case err
        (mtp-backend-check-dependencies "my-custom-mtp-detect")
      (error
       (let ((msg (error-message-string err)))
         (should (string-match-p "required program .my-custom-mtp-detect. not found" msg))
         (should (string-match-p "brew install libmtp" msg)))))))

(ert-deftest mtp-test-check-deps-present ()
  (cl-letf (((symbol-function 'executable-find)
             (lambda (_prog) "/usr/local/bin/mtp-detect")))
    (should-not (mtp-backend-check-dependencies "mtp-detect"))))

(provide 'mtp-test)

;;; mtp-test.el ends here
