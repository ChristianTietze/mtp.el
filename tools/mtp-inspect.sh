#!/bin/sh
set -e

EMACS="${EMACS:-emacs}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

if ! [ -f "$PROJECT_DIR/lisp/mtp-module.dylib" ] && ! [ -f "$PROJECT_DIR/lisp/mtp-module.so" ]; then
    echo "SKIP: mtp-module not compiled (run make module)"
    exit 0
fi

"$EMACS" --batch --init-directory="$PROJECT_DIR/dev" \
    --eval "(add-to-list 'load-path \"$PROJECT_DIR/lisp\")" \
    --eval "(require 'mtp)" \
    --eval "
(condition-case err
    (let* ((devs (mtp-devices))
           (dev (car devs)))
      (unless dev
        (message \"No MTP devices connected.\")
        (kill-emacs 0))

      (let* ((serial (plist-get dev :serial))
             (model (plist-get dev :model))
             (name (or (plist-get dev :name) model))
             (bus (plist-get dev :bus))
             (devnum (plist-get dev :devnum))
             (handle (mtp-backend-open bus devnum)))
        (message \"Device: %s (serial: %s)\" name serial)
        (message \"Model:  %s\" model)
        (message \"Bus: %d  Devnum: %d\" bus devnum)
        (message \"\")

        (let ((root-entries (mtp-module-list-dir handle 0 0)))
          (message \"=== Expected root listing (parent_id=0) ===\")
          (message \"Entries: %d\" (length root-entries))
          (message \"\")
          (let ((dirs 0) (files 0))
            (dolist (entry root-entries)
              (let ((id (plist-get entry :id))
                    (ename (plist-get entry :name))
                    (etype (plist-get entry :type))
                    (esize (plist-get entry :size)))
                (if (eq etype 'dir) (setq dirs (1+ dirs)) (setq files (1+ files)))
                (message \"  %s  %6d  id=%-4d  %s\"
                         (if (eq etype 'dir) \"d\" \"-\")
                         esize id ename)))
            (message \"\")
            (message \"Hypothesis: root has %d directories, %d files\" dirs files)))

        (let ((folder-ids (mtp-module-folder-ids handle)))
          (message \"\")
          (message \"=== All folder IDs (from LIBMTP_Get_Folder_List) ===\")
          (message \"Total folders: %d\" (length folder-ids))
          (message \"IDs: %s\" (mapconcat #'number-to-string folder-ids \", \")))

        (mtp-backend-close handle)))
  (error
   (message \"Error: %s\" (error-message-string err))
   (kill-emacs 1)))
" 2>&1 | grep -v "^Device [0-9]\|^Android device"
