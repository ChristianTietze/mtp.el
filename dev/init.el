;;; init.el --- Minimal init for mtp.el development -*- lexical-binding: t -*-

;;; Code:

(setq inhibit-startup-message t)

(add-to-list 'load-path
             (expand-file-name "../lisp" user-emacs-directory))

(require 'mtp)

;;; init.el ends here
