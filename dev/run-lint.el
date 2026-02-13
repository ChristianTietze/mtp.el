;;; run-lint.el --- Package-lint runner for mtp.el -*- lexical-binding: t -*-

;;; Code:

(require 'package)

(setq package-archives
      '(("gnu" . "https://elpa.gnu.org/packages/")
        ("melpa" . "https://melpa.org/packages/")))

(package-initialize)

(unless (package-installed-p 'package-lint)
  (package-refresh-contents)
  (package-install 'package-lint))

(require 'package-lint)

(package-lint-batch-and-exit)

;;; run-lint.el ends here
