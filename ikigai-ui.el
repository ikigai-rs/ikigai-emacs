;;; ikigai-ui.el --- Draw ikigai-ui screens as Emacs text (experiment) -*- lexical-binding: t; -*-

;; EXPERIMENT (ledger #5386), not a feature: draw an ikigai-ui screen, the model JSON
;; ikigai-ui serves (`kind', `properties', `children'), as text in an Emacs buffer.
;; There is no browser and no other process, and it works the same in a terminal frame.
;;
;; One drawer per kind, listed in `ikigai-ui-drawers'.  A kind with no drawer is shown
;; as its name and its text, and its children are still drawn: nothing is dropped.
;;
;; Forms use the built-in widget library, so TAB and S-TAB move between fields and
;; buttons and RET presses a button, with no mouse.  The HOST says where a form goes:
;; `ikigai-ui-draw' takes a :submit function, and the drawer never reads a form's
;; `action', `method', `resource' or `verb'.  With no :submit, nothing is sent.
;;
;; The package defines no face and writes no color (see ACCESSIBILITY.md); widgets use
;; the faces Emacs itself defines for them.

;;; Code:

(require 'json)
(require 'cl-lib)
(require 'subr-x)
(require 'wid-edit)

(defvar-local ikigai-ui--submit-function nil
  "The host's function for this buffer's form, called with (NAME . VALUE)s.")

(defvar-local ikigai-ui--follow-function nil
  "The host's function for this buffer's links, called with an href.")

(defvar ikigai-ui--form nil
  "While a form is drawn, a box (FIELDS) its fields push themselves onto.
Each field is (NAME REQUIRED WIDGET LABEL).")

(defconst ikigai-ui-drawers
  '(("group" . ikigai-ui--draw-group)
    ("heading" . ikigai-ui--draw-heading)
    ("text" . ikigai-ui--draw-text)
    ("link" . ikigai-ui--draw-link)
    ("table" . ikigai-ui--draw-table)
    ("form" . ikigai-ui--draw-form)
    ("field" . ikigai-ui--draw-field)
    ("choice" . ikigai-ui--draw-choice)
    ("option" . ikigai-ui--draw-option)
    ("button" . ikigai-ui--draw-button))
  "The kinds this face draws, each with its drawer.
Any other kind is shown as its name and its text.")

;;;; Reading a screen

(defun ikigai-ui-read (string)
  "Parse STRING, an ikigai-ui screen in model JSON, into alists and lists."
  (let ((json-object-type 'alist)
        (json-array-type 'list)
        (json-key-type 'symbol)
        (json-false nil)
        (json-null nil))
    (json-read-from-string string)))

(defun ikigai-ui-read-file (file)
  "Parse FILE, an ikigai-ui screen in model JSON."
  (with-temp-buffer
    (insert-file-contents file)
    (ikigai-ui-read (buffer-string))))

(defun ikigai-ui--prop (node key)
  "Property KEY of NODE, as a string when it is a number or symbol."
  (let ((v (alist-get key (alist-get 'properties node))))
    (cond ((or (null v) (stringp v) (eq v t)) v)
          (t (format "%s" v)))))

(defun ikigai-ui--children (node)
  "The child nodes of NODE."
  (alist-get 'children node))

(defun ikigai-ui--text-of (node)
  "The words NODE carries, for a kind drawn without its own drawer."
  (or (cl-some (lambda (k) (ikigai-ui--prop node k))
               '(content label caption fallback description value))
      ""))

;;;; Drawing

(defun ikigai-ui--draw (node)
  "Insert NODE at point, through its kind's drawer or as its name and text."
  (let* ((kind (alist-get 'kind node))
         (drawer (cdr (assoc kind ikigai-ui-drawers))))
    (if drawer (funcall drawer node) (ikigai-ui--draw-unknown node))))

(defun ikigai-ui--paragraph (text)
  "Insert TEXT filled to `fill-column', then a blank line."
  (let ((start (point)))
    (insert text "\n")
    (fill-region start (point))
    (insert "\n")))

(defun ikigai-ui--draw-unknown (node)
  "Show NODE, of a kind with no drawer, as its kind's name and its text.
Its children are drawn too."
  (let ((text (ikigai-ui--text-of node)))
    (ikigai-ui--paragraph
     (concat (or (alist-get 'kind node) "unnamed kind")
             (if (string-empty-p text) "" (concat ": " text))))
    (mapc #'ikigai-ui--draw (ikigai-ui--children node))))

(defun ikigai-ui--draw-group (node)
  "Draw a group: its label as a line, then its children."
  (when-let ((label (ikigai-ui--prop node 'label)))
    (insert label "\n\n"))
  (mapc #'ikigai-ui--draw (ikigai-ui--children node)))

(defun ikigai-ui--draw-heading (node)
  "Draw a heading: its words in bold, on their own line."
  (insert (propertize (or (ikigai-ui--prop node 'content) "") 'face 'bold) "\n\n"))

(defun ikigai-ui--draw-text (node)
  "Draw text as a filled paragraph."
  (ikigai-ui--paragraph (or (ikigai-ui--prop node 'content) "")))

(defun ikigai-ui--link (node)
  "Insert NODE's link widget at point; following it asks the host."
  (let ((href (ikigai-ui--prop node 'href))
        (label (or (ikigai-ui--prop node 'label) (ikigai-ui--prop node 'href) "link")))
    (widget-create 'link :button-prefix "" :button-suffix "" :help-echo href :tag label
                   :notify (lambda (&rest _) (ikigai-ui--follow href)))))

(defun ikigai-ui--draw-link (node)
  "Draw a link on its own line."
  (ikigai-ui--link node)
  (insert "\n\n"))

(defun ikigai-ui--follow (href)
  "Follow HREF through the host's function, or say that there is none."
  (if ikigai-ui--follow-function
      (funcall ikigai-ui--follow-function href)
    (message "Not followed: this screen's host gave no way to open %s" href)))

(defun ikigai-ui--cell-text (cell)
  "The words CELL shows in a table."
  (if (equal (alist-get 'kind cell) "text")
      (or (ikigai-ui--prop cell 'content) "")
    (ikigai-ui--text-of cell)))

(defun ikigai-ui--draw-table (node)
  "Draw a table: a line naming it and its size, then rows in aligned columns."
  (let* ((rows (mapcar #'ikigai-ui--children (ikigai-ui--children node)))
         (ncol (apply #'max 0 (mapcar #'length rows)))
         (widths (cl-loop for i below ncol collect
                          (apply #'max 0 (mapcar (lambda (r)
                                                   (string-width
                                                    (ikigai-ui--cell-text (or (nth i r) '()))))
                                                 rows)))))
    (insert (format "Table: %s, %d %s, %d %s\n"
                    (or (ikigai-ui--prop node 'caption) "no caption")
                    ncol (if (= ncol 1) "column" "columns")
                    (length rows) (if (= (length rows) 1) "row" "rows")))
    (dolist (row rows)
      (cl-loop for cell in row for width in widths for i from 1 do
               (let ((text (ikigai-ui--cell-text cell)))
                 (pcase (alist-get 'kind cell)
                   ("link" (ikigai-ui--link cell))
                   ("text" (insert text))
                   (kind (insert (or kind "unnamed kind") ": " text)
                         (setq text (concat (or kind "unnamed kind") ": " text))))
                 (when (< i (length row))
                   (insert (make-string (+ 2 (max 0 (- width (string-width text)))) ?\s)))))
      (insert "\n"))
    (insert "\n")))

(defun ikigai-ui--draw-form (node)
  "Draw a form: a line naming it, its description, its fields and buttons."
  (let ((ikigai-ui--form (list nil)))
    (insert "Form: " (or (ikigai-ui--prop node 'label) "untitled") "\n")
    (if-let ((description (ikigai-ui--prop node 'description)))
        (ikigai-ui--paragraph description)
      (insert "\n"))
    (mapc #'ikigai-ui--draw (ikigai-ui--children node))))

(defun ikigai-ui--remember-field (node widget)
  "Record WIDGET, drawn for NODE, in the form being drawn, if any."
  (when ikigai-ui--form
    (push (list (or (ikigai-ui--prop node 'name) (ikigai-ui--prop node 'label))
                (eq (alist-get 'required (alist-get 'properties node)) t)
                widget
                (or (ikigai-ui--prop node 'label) (ikigai-ui--prop node 'name)))
          (car ikigai-ui--form))))

(defun ikigai-ui--label-line (node &optional separator)
  "Insert NODE's label, `(required)' when it is, and SEPARATOR.
SEPARATOR defaults to `: '."
  (insert (or (ikigai-ui--prop node 'label) (ikigai-ui--prop node 'name) "field")
          (if (eq (alist-get 'required (alist-get 'properties node)) t) " (required)" "")
          (or separator ": ")))

(defun ikigai-ui--description (node)
  "Insert NODE's description indented under it, then a blank line."
  (when-let ((description (ikigai-ui--prop node 'description)))
    (insert "  " description "\n"))
  (insert "\n"))

(defun ikigai-ui--draw-field (node)
  "Draw a field: its label, an editable field, and its description."
  (ikigai-ui--label-line node)
  (ikigai-ui--remember-field
   node (widget-create (if (equal (ikigai-ui--prop node 'input) "textarea") 'text 'editable-field)
                       :size 40 :format "%v"
                       (or (ikigai-ui--prop node 'value) "")))
  (insert "\n")
  (ikigai-ui--description node))

(defun ikigai-ui--draw-choice (node)
  "Draw a choice: its label, a radio button per option, its description."
  (let* ((options (cl-remove-if-not (lambda (c) (equal (alist-get 'kind c) "option"))
                                    (ikigai-ui--children node)))
         (value-of (lambda (o) (or (ikigai-ui--prop o 'value) (ikigai-ui--prop o 'label))))
         (items (mapcar (lambda (o)
                          (list 'item :format "%t" :value (funcall value-of o)
                                :tag (or (ikigai-ui--prop o 'label) (funcall value-of o))))
                        options)))
    (ikigai-ui--label-line node ":\n")
    (ikigai-ui--remember-field
     node (apply #'widget-create 'radio-button-choice
                 :value (or (ikigai-ui--prop node 'value)
                            (and options (funcall value-of (car options))))
                 :entry-format "  %b %v\n"
                 items))
    (ikigai-ui--description node)
    (dolist (child (ikigai-ui--children node))
      (unless (memq child options) (ikigai-ui--draw child)))))

(defun ikigai-ui--draw-option (node)
  "Draw an option outside a choice as its label on a line."
  (insert (or (ikigai-ui--prop node 'label) (ikigai-ui--prop node 'value) "") "\n"))

(defun ikigai-ui--draw-button (node)
  "Draw a button.  In a form it submits the form, through the host."
  (let ((form ikigai-ui--form)
        (label (or (ikigai-ui--prop node 'label) "Button")))
    (widget-create 'push-button
                   :notify (lambda (&rest _)
                             (if form
                                 (ikigai-ui--submit form)
                               (message "%s does nothing here: it is not in a form" label)))
                   label)
    (insert "\n\n")))

;;;; Submitting

(defun ikigai-ui--submit (form)
  "Send FORM's values to the host's submit function, and return them.
Return nil when nothing was sent.
A required field left empty stops the send and is named in the echo area."
  (let* ((fields (reverse (car form)))
         (values (mapcar (lambda (f)
                           (let ((v (widget-value (nth 2 f))))
                             (cons (nth 0 f) (cond ((stringp v) (string-trim-right v))
                                                   ((null v) "")
                                                   (t (format "%s" v))))))
                         fields))
         (missing (cl-loop for f in fields for v in values
                           when (and (nth 1 f) (string-empty-p (string-trim (cdr v))))
                           collect (nth 3 f))))
    (cond
     (missing
      (message "Not sent. Required and empty: %s" (string-join missing ", "))
      nil)
     ((not ikigai-ui--submit-function)
      (user-error "Not sent: this screen's host gave no place to send the form"))
     (t
      (funcall ikigai-ui--submit-function values)
      (message "Sent %d %s." (length values) (if (= (length values) 1) "field" "fields"))
      values))))

;;;; The buffer

(defvar ikigai-ui-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map widget-keymap)
    map)
  "Keys in an ikigai-ui buffer: the widget keys (TAB, S-TAB, RET).")

(define-derived-mode ikigai-ui-mode nil "ikigai-ui"
  "A drawn ikigai-ui screen.
TAB and S-TAB move between fields and buttons; RET presses one."
  (setq-local truncate-lines nil))

;;;###autoload
(defun ikigai-ui-draw (screen &rest options)
  "Draw SCREEN, a parsed ikigai-ui screen, in a buffer and return the buffer.
OPTIONS is a plist: :buffer (a name, default \"*ikigai-ui*\"),
:submit (a function the host gives, called with the form's (NAME . VALUE)
alist; the screen never says where a form goes) and :follow (a function
called with a link's href)."
  (let ((buffer (get-buffer-create (or (plist-get options :buffer) "*ikigai-ui*"))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (ikigai-ui-mode)
        (remove-overlays)
        (erase-buffer)
        (setq ikigai-ui--submit-function (plist-get options :submit)
              ikigai-ui--follow-function (plist-get options :follow))
        (ikigai-ui--draw screen)
        (widget-setup)
        (goto-char (point-min))))
    buffer))

;;;###autoload
(defun ikigai-ui-open-file (file)
  "Draw the ikigai-ui screen saved in FILE, with no submit target, and show it."
  (interactive "fikigai-ui screen (JSON): ")
  (pop-to-buffer (ikigai-ui-draw (ikigai-ui-read-file file))))

(provide 'ikigai-ui)
;;; ikigai-ui.el ends here
