;;; test-helper.el --- Test setup for mtp.el -*- lexical-binding: t -*-

;;; Code:

(defvar mtp-test--original-executable-find (symbol-function 'executable-find))

(defun executable-find (command &optional remote)
  "Mock executable-find for tests.
Returns mock paths for mtp-* programs, delegates to original for others."
  (if (string-prefix-p "mtp-" command)
      (concat "/usr/local/bin/" command)
    (funcall mtp-test--original-executable-find command remote)))

(defvar mtp-test-directory
  (file-name-directory (or load-file-name (buffer-file-name)))
  "Directory containing the test files.")

(defun mtp-test-get-stdout-buffer (destination)
  "Extract stdout buffer from DESTINATION parameter.
DESTINATION can be a buffer or a list (BUFFER STDERR-FILE)."
  (if (listp destination)
      (car destination)
    destination))

(defun mtp-test-get-stderr-file (destination)
  "Extract stderr file from DESTINATION parameter.
DESTINATION can be a buffer or a list (BUFFER STDERR-FILE)."
  (when (listp destination)
    (cadr destination)))

(with-eval-after-load 'mtp-backend
  (setq mtp-backend-type 'cli))

(provide 'test-helper)

;;; test-helper.el ends here
