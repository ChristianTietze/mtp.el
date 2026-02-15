;;; init.el --- Minimal init for mtp.el development -*- lexical-binding: t -*-

;;; Code:

(setq inhibit-startup-message t)

(add-to-list 'load-path
             (expand-file-name "../lisp" user-emacs-directory))

(require 'mtp)

;;; init.el ends here
(custom-set-variables
 ;; custom-set-variables was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 '(mtp-known-devices
   '(("61A3BA12C3A9BA9262921A907278B6C5" :name "Supernote_A5_X2_Manta"
      :bookmarks nil))))
(custom-set-faces
 ;; custom-set-faces was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 )
