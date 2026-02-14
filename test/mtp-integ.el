;;; mtp-integ.el --- Integration tests for mtp.el -*- lexical-binding: t -*-

;;; Code:

(require 'mtp)
(require 'cl-lib)

(defvar mtp-integ--test-dir
  (file-name-directory (or load-file-name (buffer-file-name))))

(defun mtp-integ-device-available-p ()
  (not (null (mtp-devices))))

(defun mtp-integ-assert (condition message)
  (unless condition
    (error "ASSERTION FAILED: %s" message)))

(defun mtp-integ-run-test (test-fn)
  (condition-case err
      (progn (funcall test-fn) t)
    (error (format "ERROR: %s" (error-message-string err)))))

(defun mtp-integ-load-device-expect (serial)
  (let ((file (expand-file-name (format "devices/%s.eld" serial)
                                mtp-integ--test-dir)))
    (when (file-exists-p file)
      (with-temp-buffer
        (insert-file-contents file)
        (read (current-buffer))))))

(defun mtp-integ-test-detect ()
  (let ((devices (mtp-devices)))
    (mtp-integ-assert devices "mtp-devices returned nil")
    (dolist (dev devices)
      (mtp-integ-assert (stringp (plist-get dev :model))
                        (format "device :model is not a string: %S" (plist-get dev :model)))
      (mtp-integ-assert (stringp (plist-get dev :serial))
                        (format "device :serial is not a string: %S" (plist-get dev :serial)))
      (mtp-integ-assert (integerp (plist-get dev :bus))
                        (format "device :bus is not an integer: %S" (plist-get dev :bus)))
      (mtp-integ-assert (integerp (plist-get dev :devnum))
                        (format "device :devnum is not an integer: %S" (plist-get dev :devnum)))
      (mtp-integ-assert (plist-get dev :storage-id)
                        "device :storage-id is nil")
      (mtp-integ-assert (plist-get dev :storage-total)
                        "device :storage-total is nil")
      (mtp-integ-assert (plist-get dev :storage-free)
                        "device :storage-free is nil"))))

(defun mtp-integ-test-list-devices-buffer ()
  (mtp-list-devices)
  (let ((buf (get-buffer "*MTP Devices*")))
    (mtp-integ-assert buf "*MTP Devices* buffer not created")
    (with-current-buffer buf
      (mtp-integ-assert (eq major-mode 'mtp-devices-mode)
                        (format "expected mtp-devices-mode, got %s" major-mode))
      (mtp-integ-assert (> (length tabulated-list-entries) 0)
                        "tabulated-list-entries is empty"))
    (kill-buffer buf)))

(defun mtp-integ-test-list-devices-entry ()
  (mtp-list-devices)
  (let ((buf (get-buffer "*MTP Devices*")))
    (mtp-integ-assert buf "*MTP Devices* buffer not created")
    (with-current-buffer buf
      (goto-char (point-min))
      (forward-line 1)
      (let ((id (tabulated-list-get-id)))
        (mtp-integ-assert id "tabulated-list-get-id returned nil")
        (mtp-integ-assert (stringp (plist-get id :model))
                          (format "entry :model is not a string: %S" (plist-get id :model)))))
    (kill-buffer buf)))

(defun mtp-integ-test-browse-dired ()
  (let* ((dev (car (mtp-devices)))
         (name (mtp-device-register dev))
         (expected-path (format "/mtp:%s:/" name)))
    (mtp-browse dev "/")
    (mtp-integ-assert (eq major-mode 'dired-mode)
                      (format "expected dired-mode, got %s" major-mode))
    (mtp-integ-assert (string= (dired-current-directory) expected-path)
                      (format "expected dired at %s, got %s"
                              expected-path (dired-current-directory)))))

(defun mtp-integ-test-dired-has-entries ()
  (let* ((dev (car (mtp-devices)))
         (name (mtp-device-register dev)))
    (mtp-browse dev "/")
    (let ((entry-count 0))
      (goto-char (point-min))
      (while (not (eobp))
        (when (dired-move-to-filename)
          (setq entry-count (1+ entry-count)))
        (forward-line 1))
      (mtp-integ-assert (> entry-count 0)
                        "dired buffer has no file entries"))))

(defun mtp-integ-test-expect-model (dev expect)
  (let ((actual (plist-get dev :model))
        (expected (plist-get expect :model)))
    (mtp-integ-assert (equal actual expected)
                      (format "model mismatch: expected %S, got %S"
                              expected actual))))

(defun mtp-integ-test-expect-dirs (dev expect)
  (let* ((name (mtp-device-register dev))
         (expected-dirs (plist-get expect :dirs)))
    (mtp-browse dev "/")
    (let ((listing (buffer-string)))
      (dolist (dir expected-dirs)
        (mtp-integ-assert (string-match-p (regexp-quote dir) listing)
                          (format "expected directory %S not in dired listing" dir))))))

(provide 'mtp-integ)

;;; mtp-integ.el ends here
