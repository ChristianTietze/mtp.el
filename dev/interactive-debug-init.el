;;; interactive-debug-init.el --- Interactive debug hooks for mtp.el -*- lexical-binding: t; -*-

;; Loaded by `make interactive`.

(require 'tramp)

(setq debug-on-error t)
(setq tramp-verbose 6)
(setq backtrace-on-redisplay-error t)

(defvar mtp-interactive--log-file
  (expand-file-name "test/.run/interactive/messages.log" default-directory))
(defvar mtp-interactive--run-dir
  (expand-file-name "test/.run/interactive" default-directory))

(advice-add 'message :after
            (lambda (fmt &rest args)
              (when fmt
                (let ((msg (apply #'format-message fmt args))
                      (ts (format-time-string "%H:%M:%S.%3N")))
                  (write-region (concat "[" ts "] " msg "\n")
                                nil mtp-interactive--log-file t 'silent)))))

(defun mtp-interactive--dump-debug-buffers ()
  "Persist key debug buffers for host-side inspection."
  (dolist (buf (buffer-list))
    (let ((name (buffer-name buf)))
      (cond
       ((string-prefix-p "*tramp/" name)
        (with-current-buffer buf
          (write-region (point-min) (point-max)
                        (expand-file-name "tramp-debug.log" mtp-interactive--run-dir)
                        t 'silent)))
       ((string-equal name "*Backtrace*")
        (with-current-buffer buf
          (write-region (point-min) (point-max)
                        (expand-file-name "backtrace.log" mtp-interactive--run-dir)
                        nil 'silent)))
       ((string-equal name "*Messages*")
        (with-current-buffer buf
          (write-region (point-min) (point-max)
                        (expand-file-name "messages-buffer.txt" mtp-interactive--run-dir)
                        nil 'silent)))))))

(add-hook 'kill-emacs-hook #'mtp-interactive--dump-debug-buffers)
