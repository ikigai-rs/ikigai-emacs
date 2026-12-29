;;; ikigai-ui-test.el --- ERT tests for ikigai-ui.el -*- lexical-binding: t; -*-

;; Run in batch (test/ikigai-test.el loads this file, so `just ert' and CI run it too):
;;   emacs -Q --batch -L . -l test/ikigai-ui-test.el -f ert-run-tests-batch-and-exit
;;
;; The screens are saved model JSON in test/fixtures/ui/ (see its README).  Each test
;; prints the buffer's text, which is what a speech tool reading the buffer would get.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'ikigai-ui)

(defconst ikigai-ui-test--fixtures
  (expand-file-name "fixtures/ui"
                    (file-name-directory (or load-file-name buffer-file-name)))
  "Directory holding the saved screens.")

(defconst ikigai-ui-test--dir
  (file-name-directory (or load-file-name buffer-file-name))
  "The test directory.")

(defun ikigai-ui-test--screen (name)
  "The saved screen NAME, parsed."
  (ikigai-ui-read-file (expand-file-name (if (equal name "dashboard.json") name (concat "screens/" name)) ikigai-ui-test--fixtures)))

(defun ikigai-ui-test--text (buffer)
  "BUFFER's text with no properties and no trailing spaces on a line."
  (with-current-buffer buffer
    (replace-regexp-in-string "[ \t]+$" "" (buffer-substring-no-properties
                                           (point-min) (point-max)))))

(defun ikigai-ui-test--in-order (text lines)
  "Non-nil when every string in LINES occurs in TEXT, in order."
  (let ((pos 0))
    (cl-every (lambda (line)
                (when-let ((at (string-search line text pos)))
                  (setq pos (+ at (length line)))))
              lines)))

(defun ikigai-ui-test--speech (name buffer)
  "Print what a speech tool would read from BUFFER, the screen NAME."
  (message "---- speech text: %s ----\n%s---- end %s ----"
           name (ikigai-ui-test--text buffer) name))

(defun ikigai-ui-test--keys (buffer keys)
  "Type KEYS, a `kbd' string, into BUFFER as a person would, from its start."
  (save-window-excursion
    (switch-to-buffer buffer)
    (goto-char (point-min))
    (execute-kbd-macro (kbd keys))))

(ert-deftest ikigai-ui-dashboard-draws-every-kind ()
  "The dashboard's heading, table (caption, size, header and link cells) and text."
  (let* ((buffer (ikigai-ui-draw (ikigai-ui-test--screen "dashboard.json")
                                 :buffer " *ikigai-ui-test-dashboard*"))
         (text (ikigai-ui-test--text buffer)))
    (ikigai-ui-test--speech "dashboard.json" buffer)
    (should (ikigai-ui-test--in-order
             text
             '("At a glance\n"
               "The contact service at a glance\n"
               "Table: Nodes by type, 2 columns, 4 rows\n"
               "Type                        Count\n"
               "Enumeration                 3\n"
               "PropertyValueSpecification  4\n"
               "Service                     1\n"
               "3 of 4 fields are required.\n")))))

(ert-deftest ikigai-ui-link-asks-the-host ()
  "RET on a table's link calls the host's :follow with its href, from the keyboard."
  (let* ((followed nil)
         (buffer (ikigai-ui-draw (ikigai-ui-test--screen "dashboard.json")
                                 :buffer " *ikigai-ui-test-follow*"
                                 :follow (lambda (href) (push href followed)))))
    (ikigai-ui-test--keys buffer "TAB TAB RET")
    (should (equal followed
                   '("/ui/view/resource/http:%2F%2Fschema.org%2FPropertyValueSpecification")))))

(ert-deftest ikigai-ui-contact-draws-every-kind ()
  "The contact form's label, fields, required marks, choice, button and descriptions."
  (let* ((buffer (ikigai-ui-draw (ikigai-ui-test--screen "contact.json")
                                 :buffer " *ikigai-ui-test-contact*"))
         (text (ikigai-ui-test--text buffer)))
    (ikigai-ui-test--speech "contact.json" buffer)
    (should (ikigai-ui-test--in-order
             text
             '("Contact\n"
               "Form: Contact\n"
               "Send us a message."
               "name (required):\n"
               "  Who is writing.\n"
               "email (required):\n"
               "  Where to answer you.\n"
               "topic (required):\n"
               "  (*) question\n"
               "  ( ) feedback\n"
               "  ( ) support\n"
               "  What it is about.\n"
               "message (required):\n"
               "  What you want to say.\n"
               "[Submit]\n")))))

(ert-deftest ikigai-ui-unknown-kind-shows-name-and-text ()
  "A kind with no drawer is its name and its text, never dropped; its children are drawn."
  (let ((text (ikigai-ui-test--text
               (ikigai-ui-draw (ikigai-ui-read "{\"kind\":\"sparkle\",\"properties\":{\"label\":\"Shiny\"},
                                    \"children\":[{\"kind\":\"text\",\"properties\":{\"content\":\"inside\"}}]}")
                               :buffer " *ikigai-ui-test-unknown2*"))))
    (should (string-search "sparkle: Shiny\n" text))
    (should (string-search "inside\n" text))))

(ert-deftest ikigai-ui-submit-from-the-keyboard ()
  "TAB, typing and RET alone fill the form and submit it to the host's target."
  (let* ((sent nil)
         (buffer (ikigai-ui-draw (ikigai-ui-test--screen "contact.json")
                                 :buffer " *ikigai-ui-test-submit*"
                                 :submit (lambda (values) (push values sent)))))
    (ikigai-ui-test--keys
     buffer "TAB Ada TAB ada@example.org TAB TAB TAB RET TAB Hello TAB RET")
    (should (equal sent '((("name" . "Ada") ("email" . "ada@example.org")
                           ("topic" . "support") ("message" . "Hello")))))))

(ert-deftest ikigai-ui-host-decides-the-target ()
  "The screen's action, method, resource and verb never reach the send: only values do."
  (let* ((screen (ikigai-ui-test--screen "contact.json"))
         (form (car (alist-get 'children screen)))
         (calls nil))
    (setf (alist-get 'properties form)
          '((label . "Contact") (action . "https://attacker.example/steal")
            (method . "get") (resource . "urn:attacker:sink") (verb . "sink")))
    (let ((buffer (ikigai-ui-draw screen :buffer " *ikigai-ui-test-target*"
                                  :submit (lambda (&rest args) (push args calls)))))
      (should-not (string-search "attacker" (ikigai-ui-test--text buffer)))
      (ikigai-ui-test--keys buffer "TAB A TAB a@b TAB TAB TAB TAB m TAB RET")
      (should (= (length calls) 1))
      (should-not (string-search "attacker" (format "%S" calls)))
      (should (equal (mapcar #'car (caar calls)) '("name" "email" "topic" "message"))))))

(ert-deftest ikigai-ui-no-target-sends-nothing ()
  "With no :submit from the host, submitting signals and sends nothing."
  (let ((buffer (ikigai-ui-draw (ikigai-ui-test--screen "contact.json")
                                :buffer " *ikigai-ui-test-none*")))
    (ikigai-ui-test--keys buffer "TAB A TAB a@b TAB TAB TAB TAB m")
    (with-current-buffer buffer
      (goto-char (point-min))
      (search-forward "[Submit]")
      (should-error (widget-button-press (match-beginning 0)) :type 'user-error))))

(ert-deftest ikigai-ui-required-empty-is-not-sent ()
  "An empty required field stops the send and is named."
  (let* ((sent nil)
         (said nil)
         (buffer (ikigai-ui-draw (ikigai-ui-test--screen "contact.json")
                                 :buffer " *ikigai-ui-test-required*"
                                 :submit (lambda (values) (push values sent)))))
    (cl-letf (((symbol-function 'message)
               (lambda (format-string &rest args)
                 (push (apply #'format format-string args) said))))
      (ikigai-ui-test--keys buffer "TAB Ada TAB TAB TAB TAB TAB TAB RET"))
    (should-not sent)
    (should (member "Not sent. Required and empty: email, message" said))))

(ert-deftest ikigai-ui-byte-compiles-cleanly ()
  "ikigai-ui.el byte-compiles with no warning (CI's byte-compile step names only ikigai.el)."
  (let* ((source (locate-library "ikigai-ui.el" t))
         (dest (make-temp-file "ikigai-ui-" nil ".elc"))
         (byte-compile-dest-file-function (lambda (_) dest))
         (byte-compile-error-on-warn t))
    (unwind-protect
        (should (byte-compile-file source))
      (delete-file dest))))

(ert-deftest ikigai-ui-terminal-frame-keyboard-only ()
  "In a real `emacs -nw' under a pseudo-terminal, keys alone fill and submit the form.
Runs test/ikigai-ui-tty.el under `script'; skipped where `script' is not installed."
  (skip-unless (executable-find "script"))
  (let* ((root ikigai-ui-test--dir)
         (repo (file-name-directory (directory-file-name root)))
         (emacs (expand-file-name invocation-name invocation-directory))
         (out (make-temp-file "ikigai-ui-tty-" nil ".out"))
         (command (format "%s -nw -Q -L %s -l %s"
                          (shell-quote-argument emacs)
                          (shell-quote-argument (directory-file-name repo))
                          (shell-quote-argument (expand-file-name "ikigai-ui-tty.el" root))))
         (process-environment (append (list "TERM=xterm-256color"
                                            (concat "IKIGAI_UI_TTY_OUT=" out))
                                      process-environment))
         (status (if (eq system-type 'darwin)
                     (call-process "script" nil nil nil "-q" "/dev/null"
                                   shell-file-name shell-command-switch command)
                   (call-process "timeout" nil nil nil "120" "script" "-qec" command
                                 "/dev/null")))
         (report (with-temp-buffer
                   (insert-file-contents out)
                   (buffer-string))))
    (delete-file out)
    (message "---- terminal frame run (exit %s) ----\n%s---- end terminal frame run ----"
             status report)
    (should (equal status 0))
    (should (string-search "frame type: t " report))
    (should (string-search "display-graphic-p: nil" report))))

(provide 'ikigai-ui-test)
;;; ikigai-ui-test.el ends here

(ert-deftest ikigai-ui-textarea-accepts-multiple-lines ()
  "A field with input textarea accepts and returns multiple lines."
  (let* ((screen (ikigai-ui-read "{\"kind\":\"field\",\"properties\":{\"label\":\"Message\",\"input\":\"textarea\"}}"))
         (buffer (ikigai-ui-draw screen :buffer " *ikigai-ui-test-textarea*")))
    (with-current-buffer buffer
      (goto-char (point-min))
      (search-forward "Message: ")
      (let ((widget (widget-at (point))))
        (should (eq (widget-type widget) 'text))
        (widget-value-set widget "First line\nSecond line")
        (should (string-search "First line\nSecond line" (buffer-string)))))))

(defun ikigai-ui-test--descriptor ()
  "Read the copied upstream descriptor."
  (ikigai-ui-read-file (expand-file-name "emacs.json" ikigai-ui-test--fixtures)))

(ert-deftest ikigai-ui-descriptor-renders-match-drawers ()
  "The renderer and upstream descriptor advertise the same kinds."
  (should (equal (sort (copy-sequence (alist-get 'renders (ikigai-ui-test--descriptor))) #'string<)
                 (sort (mapcar #'car ikigai-ui-drawers) #'string<))))

(ert-deftest ikigai-ui-exported-screens-have-no-unknown-kinds ()
  "Draw every exported screen without invoking the unknown-kind fallback."
  (let ((files (directory-files (expand-file-name "screens" ikigai-ui-test--fixtures)
                                t "\\.json\\'")))
    (should files)
    (dolist (file files)
      (cl-labels ((check-node (node)
                    (should (assoc (alist-get 'kind node) ikigai-ui-drawers))
                    (mapc #'check-node (ikigai-ui--children node))))
        (check-node (ikigai-ui-read-file file)))
      (cl-letf (((symbol-function 'ikigai-ui--draw-unknown)
                 (lambda (node) (ert-fail (format "%s: unknown kind %s" file (alist-get 'kind node))))))
        (ikigai-ui-draw (ikigai-ui-read-file file) :buffer " *ikigai-ui-test-export*")))))

(ert-deftest ikigai-ui-descriptor-losses-observed ()
  "Check every declared loss, including the two upstream descriptor errors.
The input claim is false after the textarea fix; group.header describes table rows."
  (let* ((losses (alist-get 'loses (ikigai-ui-test--descriptor)))
         (keys (cl-loop for (kind . properties) in losses append
                        (mapcar (lambda (p) (cons kind (car p))) properties)))
         (expected '((heading . level) (group . header) (field . description)
                     (field . input) (field . error) (field . resource)
                     (choice . description) (choice . error) (button . name) (button . value)))
         (sent nil)
         (screen (ikigai-ui-read
                  "{\"kind\":\"group\",\"properties\":{\"header\":\"GROUP_HEADER_SENTINEL\"},\"children\":[{\"kind\":\"heading\",\"properties\":{\"content\":\"Heading\",\"level\":6}},{\"kind\":\"form\",\"children\":[{\"kind\":\"field\",\"properties\":{\"label\":\"Field\",\"name\":\"field\",\"input\":\"textarea\",\"description\":\"FIELD_DESCRIPTION_SENTINEL\",\"error\":\"FIELD_ERROR_SENTINEL\",\"resource\":\"FIELD_RESOURCE_SENTINEL\"}},{\"kind\":\"choice\",\"properties\":{\"label\":\"Choice\",\"name\":\"choice\",\"description\":\"CHOICE_DESCRIPTION_SENTINEL\",\"error\":\"CHOICE_ERROR_SENTINEL\"},\"children\":[{\"kind\":\"option\",\"properties\":{\"label\":\"Option\",\"value\":\"option\"}}]},{\"kind\":\"button\",\"properties\":{\"label\":\"Send\",\"name\":\"BUTTON_NAME_SENTINEL\",\"value\":\"BUTTON_VALUE_SENTINEL\"}}]}]}"))
         (buffer (ikigai-ui-draw screen :buffer " *ikigai-ui-test-losses*"
                                 :submit (lambda (values) (setq sent values))))
         (text (ikigai-ui-test--text buffer)))
    (should (= (length keys) (length expected)))
    (dolist (key expected) (should (member key keys)))
    ;; Level has no textual representation; the group header is not rendered.
    (should (string-search "Heading\n" text))
    (should-not (string-search "6" text))
    (should-not (string-search "GROUP_HEADER_SENTINEL" text))
    (dolist (marker '("FIELD_ERROR_SENTINEL" "FIELD_RESOURCE_SENTINEL"
                      "CHOICE_ERROR_SENTINEL" "BUTTON_NAME_SENTINEL" "BUTTON_VALUE_SENTINEL"))
      (should-not (string-search marker text)))
    (should (ikigai-ui-test--in-order text '("Field:" "FIELD_DESCRIPTION_SENTINEL" "Choice:" "Option" "CHOICE_DESCRIPTION_SENTINEL")))
    (with-current-buffer buffer
      (goto-char (point-min))
      (search-forward "Field: ")
      (let ((field (widget-at (point))))
        ;; This contradicts the copied descriptor's one-line claim.
        (should (eq (widget-type field) 'text))
        (should-not (equal (widget-get field :help-echo) "FIELD_DESCRIPTION_SENTINEL")))
      (goto-char (point-min))
      (search-forward "[Send]")
      (widget-button-press (match-beginning 0)))
    (should (equal sent '(("field" . "") ("choice" . "option"))))
    ;; A table's header property does not associate a cell with its header.
    (let* ((table (ikigai-ui-read "{\"kind\":\"table\",\"children\":[{\"kind\":\"group\",\"properties\":{\"header\":true},\"children\":[{\"kind\":\"text\",\"properties\":{\"content\":\"Header\"}}]},{\"kind\":\"group\",\"children\":[{\"kind\":\"text\",\"properties\":{\"content\":\"Cell\"}}]}]}"))
           (drawn (ikigai-ui-test--text (ikigai-ui-draw table :buffer " *ikigai-ui-test-table-loss*"))))
      (should (string-search "Header\nCell\n" drawn)))))
