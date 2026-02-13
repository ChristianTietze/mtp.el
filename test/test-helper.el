;;; test-helper.el --- Test setup for mtp.el -*- lexical-binding: t -*-

;;; Code:

(defvar mtp-test--original-executable-find (symbol-function 'executable-find))

(defun executable-find (command &optional remote)
  "Mock executable-find for tests.
Returns mock paths for mtp-* programs, delegates to original for others."
  (if (string-prefix-p "mtp-" command)
      (concat "/usr/local/bin/" command)
    (funcall mtp-test--original-executable-find command remote)))

(provide 'test-helper)

;;; test-helper.el ends here
