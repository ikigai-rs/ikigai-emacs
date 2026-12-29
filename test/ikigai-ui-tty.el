;;; ikigai-ui-tty.el --- Draw and submit an ikigai-ui screen in a terminal frame -*- lexical-binding: t; -*-

;; Not an ERT file: this runs in a real terminal frame, `emacs -nw', under a pseudo-terminal:
;;   script -qec "emacs -nw -Q -L . -l test/ikigai-ui-tty.el" /dev/null   (util-linux, CI)
;;   script -q /dev/null emacs -nw -Q -L . -l test/ikigai-ui-tty.el      (BSD, macOS)
;; It draws both saved screens, fills and submits the contact form with keys alone, writes
;; what it saw to $IKIGAI_UI_TTY_OUT (default ikigai-ui-tty.out) and exits 0 only when the
;; frame was a terminal frame and the host's target got the typed values.

;;; Code:

(require 'ikigai-ui)

(defconst ikigai-ui-tty--fixtures
  (expand-file-name "fixtures/ui" (file-name-directory load-file-name)))

(defun ikigai-ui-tty--text (buffer)
  "BUFFER's text with no properties and no trailing spaces on a line."
  (with-current-buffer buffer
    (replace-regexp-in-string "[ \t]+$" "" (buffer-substring-no-properties
                                           (point-min) (point-max)))))

(defun ikigai-ui-tty--run ()
  "Draw, type, submit, record, exit."
  (let ((out (or (getenv "IKIGAI_UI_TTY_OUT") "ikigai-ui-tty.out"))
        (expected '(("name" . "Ada") ("email" . "ada@example.org")
                    ("topic" . "support") ("message" . "Hello")))
        (sent nil) (status 1) (report ""))
    (condition-case err
        (let ((dashboard (ikigai-ui-draw
                          (ikigai-ui-read-file (expand-file-name "dashboard.json" ikigai-ui-tty--fixtures))
                          :buffer "*ikigai-ui-dashboard*"))
              (contact (ikigai-ui-draw
                        (ikigai-ui-read-file (expand-file-name "screens/contact.json" ikigai-ui-tty--fixtures))
                        :buffer "*ikigai-ui-contact*"
                        :submit (lambda (values) (setq sent values)))))
          (switch-to-buffer contact)
          (redisplay t)
          (goto-char (point-min))
          (execute-kbd-macro
           (kbd "TAB Ada TAB ada@example.org TAB TAB TAB RET TAB Hello TAB RET"))
          (redisplay t)
          (setq report
                (format (concat "emacs: %s\nframe type: %S (t is a terminal frame)\n"
                                "display-graphic-p: %S\ntty type: %s\nwindow: %dx%d\n"
                                "sent to host target: %S\nexpected: %S\n\n"
                                "---- dashboard buffer ----\n%s\n"
                                "---- contact buffer after typing ----\n%s")
                        emacs-version (framep (selected-frame)) (display-graphic-p)
                        (tty-type) (window-total-width) (window-total-height)
                        sent expected
                        (ikigai-ui-tty--text dashboard) (ikigai-ui-tty--text contact)))
          (when (and (eq (framep (selected-frame)) t)
                     (not (display-graphic-p))
                     (equal sent expected))
            (setq status 0)))
      (error (setq report (format "error: %S\n" err))))
    (with-temp-file out (insert report (format "\nexit status: %d\n" status)))
    (kill-emacs status)))

(run-with-timer 0.5 nil #'ikigai-ui-tty--run)
;;; ikigai-ui-tty.el ends here
