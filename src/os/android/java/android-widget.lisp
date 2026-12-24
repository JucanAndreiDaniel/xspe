;;;; android-widget.lisp - Java classes of android-widget, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/app/" "PendingIntent" "Service")
  ("android/content/" "ContentResolver" "Context" "Intent")
  ("android/content/res/" "ColorStateList" "Resources" "Resources$Theme" "TypedArray")
  ("android/database/" "ContentObserver" "Cursor" "DataSetObserver")
  ("android/graphics/" "Bitmap" "BitmapFactory" "BlendMode" "Canvas" "ColorFilter" "Matrix"
    "Matrix$ScaleToFit" "Paint" "Paint$FontMetricsInt" "PixelFormat" "Point" "PorterDuff$Mode" "Rect" "RectF"
    "Typeface")
  ("android/graphics/drawable/" "Animatable" "BitmapDrawable" "Drawable" "Drawable$Callback" "LayerDrawable")
  ("android/hardware/" "SensorManager")
  ("android/media/" "MediaPlayer")
  ("android/net/" "Uri")
  ("android/os/" "Bundle" "Handler" "IBinder" "LocaleList" "Looper" "Parcel" "Parcelable" "Parcelable$Creator")
  ("android/text/" "Editable" "Editable$Factory" "InputFilter" "InputType" "Layout" "Layout$Alignment"
    "PrecomputedText$Params" "Selection" "Spannable" "Spannable$Factory" "Spanned" "StaticLayout$Builder"
    "TextDirectionHeuristic" "TextPaint" "TextUtils" "TextUtils$TruncateAt" "TextWatcher")
  ("android/text/format/" "DateFormat")
  ("android/text/method/" "KeyListener" "MovementMethod" "TransformationMethod")
  ("android/transition/" "Transition")
  ("android/util/" "AttributeSet" "DisplayMetrics" "Log" "Size" "SparseArray" "SparseBooleanArray"
    "TypedValue")
  ("android/view/" "ActionProvider" "Gravity" "KeyEvent" "LayoutInflater" "MenuItem" "MotionEvent"
    "SoundEffectConstants" "SurfaceView" "View" "View$BaseSavedState" "View$MeasureSpec"
    "View$OnClickListener" "View$OnTouchListener" "ViewConfiguration" "ViewGroup" "ViewGroup$LayoutParams"
    "ViewGroup$MarginLayoutParams" "ViewParent" "ViewTreeObserver"
    "ViewTreeObserver$OnTouchModeChangeListener" "WindowManager" "WindowManager$LayoutParams")
  ("android/view/animation/" "AnimationUtils" "Interpolator")
  ("android/view/inputmethod/" "EditorInfo")
  ("android/view/textclassifier/" "TextClassifier")
  ("android/widget/" "AbsListView" "AbsListView$1" "AbsListView$LayoutParams" "AbsListView$OnScrollListener"
    "AbsSeekBar" "AbsSpinner" "AbsSpinner$1" "AbsSpinner$SavedState" "AbsSpinner$SavedState$1" "Adapter"
    "AdapterView" "AdapterView$OnItemClickListener" "AdapterView$OnItemLongClickListener"
    "AdapterView$OnItemSelectedListener" "ArrayAdapter" "ArrayAdapter$ArrayFilter" "AutoCompleteTextView"
    "AutoCompleteTextView$1" "AutoCompleteTextView$OnDismissListener" "AutoCompleteTextView$Validator"
    "BaseAdapter" "Button" "CheckBox" "Checkable" "CompoundButton" "CompoundButton$OnCheckedChangeListener"
    "CursorAdapter" "CursorAdapter$1" "CursorAdapter$2" "CursorAdapter$3" "DatePicker"
    "DatePicker$OnDateChangedListener" "EdgeEffect" "EditText" "Filter" "Filter$FilterListener"
    "Filter$FilterResults" "FilterQueryProvider" "Filterable" "FrameLayout" "FrameLayout$LayoutParams"
    "HeaderViewListAdapter" "HorizontalScrollView" "HorizontalScrollView$1" "ImageButton" "ImageView"
    "ImageView$ScaleType" "LinearLayout" "LinearLayout$LayoutParams" "ListAdapter" "ListView"
    "ListView$FixedViewInfo" "Magnifier" "Magnifier$Builder" "MediaController"
    "MediaController$MediaPlayerControl" "MultiAutoCompleteTextView" "MultiAutoCompleteTextView$Tokenizer"
    "OverScroller" "PopupMenu" "PopupMenu$OnDismissListener" "PopupWindow" "PopupWindow$OnDismissListener"
    "PopupWindow$PopupDecorView" "ProgressBar" "RadioButton" "RadioGroup" "RadioGroup$OnCheckedChangeListener"
    "RatingBar" "RatingBar$OnRatingBarChangeListener" "RelativeLayout" "RelativeLayout$LayoutParams"
    "RemoteViews" "RemoteViews$1" "RemoteViews$Action" "RemoteViews$RemoteCollectionItems"
    "RemoteViews$RemoteCollectionItems$Builder" "RemoteViewsService" "ResourceCursorAdapter" "ScrollAxis"
    "ScrollDrag" "ScrollDrag$Target" "ScrollView" "ScrollView$1" "Scroller" "SeekBar"
    "SeekBar$OnSeekBarChangeListener" "ShareActionProvider" "SimpleCursorAdapter"
    "SimpleCursorAdapter$ViewBinder" "Space" "Spinner" "SpinnerAdapter" "Switch" "TabHost"
    "TabHost$ContentStrategy" "TabHost$OnTabChangeListener" "TabHost$SavedState" "TabHost$SavedState$1"
    "TabHost$TabContentFactory" "TabHost$TabSpec" "TabHost$TabSpec$1" "TabHost$TabSpec$2" "TabHost$TabSpec$3"
    "TabWidget" "TabWidget$OnTabSelectionChanged" "TextView" "TextView$BufferType" "TextView$ChangeWatcher"
    "TextView$OnEditorActionListener" "ThemedSpinnerAdapter" "TimePicker" "TimePicker$OnTimeChangedListener"
    "Toast" "VideoView" "WrapperListAdapter")
  ("android/widget/inline/" "InlinePresentationSpec" "InlinePresentationSpec$Builder")
  ("java/io/" "InputStream")
  ("java/lang/" "Boolean" "CharSequence" "Character" "Class" "Enum" "Exception" "Float"
    "IllegalArgumentException" "IllegalStateException" "Integer" "Long" "Math" "NullPointerException" "Object"
    "Runnable" "RuntimeException" "String" "System" "Thread" "Throwable" "UnsupportedOperationException")
  ("java/lang/reflect/" "Method")
  ("java/util/" "ArrayDeque" "ArrayList" "Arrays" "Calendar" "Collection" "Collections" "Comparator"
    "GregorianCalendar" "List" "Locale" "Map")
  ("java/util/function/" "Consumer" "IntPredicate" "Predicate")
  ("java/util/stream/" "IntStream")
  ("snx/android/" "Device"))
(java-class "~AbsListView;"
  (:super "~AdapterView;"
    :interfaces
    ("~TextWatcher;" "Landroid/view/ViewTreeObserver$OnGlobalLayoutListener;" "~Filter$FilterListener;"
      "~ViewTreeObserver$OnTouchModeChangeListener;") :access (:public :abstract) :source t)
  (:consts ("CHOICE_MODE_NONE" 0) ("CHOICE_MODE_SINGLE" 1) ("CHOICE_MODE_MULTIPLE" 2)
    ("CHOICE_MODE_MULTIPLE_MODAL" 3) ("TRANSCRIPT_MODE_DISABLED" 0) ("TRANSCRIPT_MODE_NORMAL" 1)
    ("TRANSCRIPT_MODE_ALWAYS_SCROLL" 2))
  (:field "mAdapter" "~ListAdapter;")
  (:field "choiceMode" "I" (:private))
  (:field "checkStates" "~SparseBooleanArray;" (:private :final))
  (:field "onScrollListener" "~AbsListView$OnScrollListener;" (:private))
  (:field "selector" "~Drawable;" (:private))
  (:fields "Z" (:private) "drawSelectorOnTop" "stackFromBottom" "fastScroll" "textFilter" "smoothScrollbar"
    "scrollingCache")
  (:fields "I" (:private) "transcriptMode" "cacheColorHint")
  (:field "touchSlop" "I" (:private :final))
  (:fields "F" (:private) "downX" "downY" "lastY")
  (:field "dragging" "Z" (:private))
  (:field "dataSetObserver" "~DataSetObserver;" (:private :final))
  (:field "selectedChildViewEnabled" "Z" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~AdapterView;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "choiceMode" (java-sget "CHOICE_MODE_NONE"))
    (java-set-field "checkStates" (java-new "~SparseBooleanArray;" "()V"))
    (java-set-field "smoothScrollbar" 1)
    (java-set-field "dataSetObserver" (java-new "~AbsListView$1;" "(~AbsListView;)V" this))
    (java-set-field "touchSlop"
      (dex-invoke-virtual
        (dex-invoke-static "~ViewConfiguration;" "get" "(~Context;)~ViewConfiguration;" context)
        "~ViewConfiguration;" "getScaledTouchSlop" "()I"))
    (dex-invoke-virtual this :self "setFocusableInTouchMode" "(Z)V" 1)
    (dex-invoke-virtual this :self "setWillNotDraw" "(Z)V" 0))
  (:get "getAdapter" "mAdapter")
  (:method "setAdapter" "(~ListAdapter;)V" (adapter) (:public)
    (when (dex-if-nez (java-field "mAdapter"))
      (dex-invoke-interface (java-field "mAdapter") "~ListAdapter;" "unregisterDataSetObserver"
        "(~DataSetObserver;)V" (java-field "dataSetObserver")))
    (java-set-field "mAdapter" adapter)
    (when (dex-if-nez adapter)
      (dex-invoke-interface adapter "~ListAdapter;" "registerDataSetObserver" "(~DataSetObserver;)V"
        (java-field "dataSetObserver")))
    (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "clear" "()V")
    (dex-iput this "~AdapterView;" "firstPosition" "I" 0)
    (dex-iput this "~AdapterView;" "selectedPosition" "I" (dex-sget "~AdapterView;" "INVALID_POSITION" "I"))
    (dex-invoke-virtual this :self "updateEmptyStatus" "()V")
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "getSelectedView" "()~View;" () (:public)
    (let ((i (dex-sub-int (dex-iget this "~AdapterView;" "selectedPosition" "I")
               (dex-iget this "~AdapterView;" "firstPosition" "I"))))
      (java-return (if (and
                         (dex-if-gez i)
                         (dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I")))
                     (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)
                     0))))
  (:method "setChoiceMode" "(I)V" (choice-mode) (:public)
    (java-set-field "choiceMode" choice-mode)
    (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "clear" "()V"))
  (:get "getChoiceMode" "choiceMode")
  (:method "setItemChecked" "(IZ)V" (position value) (:public)
    (when (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_NONE")) (java-return))
    (when (and (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_SINGLE")) (dex-if-nez value))
      (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "clear" "()V"))
    (if (dex-if-nez value)
      (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "put" "(IZ)V" position 1)
      (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "delete" "(I)V" position))
    (java-self "refreshChecked" this))
  (:method "isItemChecked" "(I)Z" (position) (:public)
    (java-return (b2i (and
                        (dex-if-ne (java-field "choiceMode") (java-sget "CHOICE_MODE_NONE"))
                        (dex-if-nez (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;"
                                      "get" "(I)Z" position))))))
  (:method "getCheckedItemPosition" "()I" () (:public)
    (java-return (if (and
                       (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_SINGLE"))
                       (dex-if-eq
                         (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "size" "()I") 1))
                   (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "keyAt" "(I)I" 0)
                   (dex-sget "~AdapterView;" "INVALID_POSITION" "I"))))
  (:method "getCheckedItemPositions" "()~SparseBooleanArray;" () (:public)
    (java-return (if (dex-if-ne (java-field "choiceMode") (java-sget "CHOICE_MODE_NONE"))
                   (java-field "checkStates")
                   0)))
  (:method "getCheckedItemCount" "()I" () (:public)
    (let ((n 0))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "size"
                                   "()I"))
                    (setq i (dex-add-int i 1)))
          (when (dex-if-nez (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "valueAt"
                              "(I)Z" i))
            (setq n (dex-add-int n 1)))))
      (java-return n)))
  (:method "getCheckedItemIds" "()[J" () (:public)
    (when (or
            (dex-if-eqz (java-field "mAdapter"))
            (not (dex-if-nez (dex-invoke-interface (java-field "mAdapter") "~ListAdapter;" "hasStableIds"
                               "()Z"))))
      (java-return (dex-new-array "[J" 0)))
    (let ((ids (dex-new-array "[J" (java-self "getCheckedItemCount" this))))
      (let* ((i 0) (n 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "size"
                                   "()I"))
                    (setq i (dex-add-int i 1)))
          (when (dex-if-nez (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "valueAt"
                              "(I)Z" i))
            (let* ((%array-3 ids)
                   (%index-4 (let* ((%old-5 n) (%new-6 (dex-add-int %old-5 1))) (setq n %new-6) %old-5)))
              (dex-aput-wide %array-3 %index-4
                (dex-invoke-interface (java-field "mAdapter") "~ListAdapter;" "getItemId" "(I)J"
                  (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "keyAt" "(I)I" i)))))))
      (java-return ids)))
  (:method "clearChoices" "()V" () (:public)
    (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "clear" "()V")
    (java-self "refreshChecked" this))
  (:method "refreshChecked" "()V" () ()
    :form
    (let ((ch 0))
      (block method
        (when (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_NONE")) (java-return))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                      (setq i (dex-add-int i 1)))
            (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
              (let ((on (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "get" "(I)Z"
                          (dex-add-int (dex-iget this "~AdapterView;" "firstPosition" "I") i))))
                (if (java-instance ch "~Checkable;" c)
                  (dex-invoke-interface ch "~Checkable;" "setChecked" "(Z)V" on)
                  (dex-invoke-virtual c "~View;" "setActivated" "(Z)V" on)))))))))
  (:method "performItemClick" "(~View;IJ)Z" (view position id) (:public)
    (if (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_SINGLE"))
      (java-self "setItemChecked" this position 1)
      (when (or
              (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_MULTIPLE"))
              (dex-if-eq (java-field "choiceMode") (java-sget "CHOICE_MODE_MULTIPLE_MODAL")))
        (java-self "setItemChecked" this position
          (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "checkStates") "~SparseBooleanArray;" "get"
                                  "(I)Z" position)))))))
    (java-return (dex-invoke-super this "~AdapterView;" "performItemClick" "(~View;IJ)Z" view position id)))
  (:method "setOnScrollListener" "(~AbsListView$OnScrollListener;)V" (l) (:public)
    (java-set-field "onScrollListener" l)
    (when (dex-if-nez l) (java-self "reportScroll" this)))
  (:method "reportScroll" "()V" () ()
    (when (dex-if-nez (java-field "onScrollListener"))
      (dex-invoke-interface (java-field "onScrollListener") "~AbsListView$OnScrollListener;" "onScroll"
        "(~AbsListView;III)V" this (dex-iget this "~AdapterView;" "firstPosition" "I")
        (dex-invoke-virtual this :self "getChildCount" "()I") (dex-invoke-virtual this :self "getCount" "()I"))))
  (:set "setSelector" "selector" sel)
  (:method "setSelector" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setSelector" "(~Drawable;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:get "getSelector" "selector")
  (:set "setDrawSelectorOnTop" "drawSelectorOnTop" on-top)
  (:get "isDrawSelectorOnTop" "drawSelectorOnTop")
  (:set "setStackFromBottom" "stackFromBottom" stack-from-bottom)
  (:get "isStackFromBottom" "stackFromBottom")
  (:set "setFastScrollEnabled" "fastScroll" enabled)
  (:get "isFastScrollEnabled" "fastScroll")
  (:set "setTextFilterEnabled" "textFilter" text-filter-enabled)
  (:get "isTextFilterEnabled" "textFilter")
  (:set "setSmoothScrollbarEnabled" "smoothScrollbar" enabled)
  (:get "isSmoothScrollbarEnabled" "smoothScrollbar")
  (:set "setScrollingCacheEnabled" "scrollingCache" enabled)
  (:get "isScrollingCacheEnabled" "scrollingCache")
  (:set "setTranscriptMode" "transcriptMode" mode)
  (:get "getTranscriptMode" "transcriptMode")
  (:set "setCacheColorHint" "cacheColorHint" color)
  (:get "getCacheColorHint" "cacheColorHint")
  (:method "setRecyclerListener" "(Landroid/widget/AbsListView$RecyclerListener;)V" (listener) (:public))
  (:method "scrollListBy" "(I)V" (y) (:public) (java-self "scrollContentBy" this y))
  (:method "canScrollList" "(I)Z" (direction) (:public)
    (let ((n (dex-invoke-virtual this :self "getChildCount" "()I")))
      (when (dex-if-eqz n) (java-return 0))
      (when (dex-if-gtz direction)
        (java-return (b2i (or
                            (dex-if-lt (dex-add-int (dex-iget this "~AdapterView;" "firstPosition" "I") n)
                              (dex-invoke-virtual this :self "getCount" "()I"))
                            (dex-if-gt
                              (dex-invoke-virtual
                                (dex-invoke-virtual this :self "getChildAt" "(I)~View;" (dex-sub-int n 1))
                                "~View;" "getBottom" "()I")
                              (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
                                (dex-invoke-virtual this :self "getPaddingBottom" "()I")))))))
      (java-return (b2i (or
                          (dex-if-gtz (dex-iget this "~AdapterView;" "firstPosition" "I"))
                          (dex-if-lt
                            (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)
                              "~View;" "getTop" "()I") (dex-invoke-virtual this :self "getPaddingTop" "()I")))))))
  (:method "smoothScrollToPosition" "(I)V" (position) (:public)
    (dex-invoke-virtual this :self "setSelection" "(I)V" position))
  (:method "smoothScrollToPositionFromTop" "(II)V" (position offset) (:public)
    (java-self "setSelectionFromTop" this position offset))
  (:method "smoothScrollToPositionFromTop" "(III)V" (position offset duration) (:public)
    (java-self "setSelectionFromTop" this position offset))
  (:method "invalidateViews" "()V" () (:public)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "smoothScrollBy" "(II)V" (distance duration) (:public) (java-self "scrollListBy" this distance))
  (:method "setSelectionFromTop" "(II)V" (position y) (:public)
    (dex-invoke-virtual this :self "setSelection" "(I)V" position))
  (:method "scrollContentBy" "(I)V" (dy) (:abstract))
  (:method "onInterceptTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual ev "~MotionEvent;" "getActionMasked" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((2) case-5) (:default case-6))
          case-3
          (java-set-field "downX" (dex-invoke-virtual ev "~MotionEvent;" "getX" "()F"))
          (java-set-field "downY" (let ((%value-4 (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")))
                                    (java-set-field "lastY" %value-4)
                                    %value-4))
          (java-set-field "dragging" 0)
          (java-return 0)
          case-5
          (when (and
                  (not (dex-if-nez (java-field "dragging")))
                  (dex-if-gtz (dex-cmpl-float
                                (dex-invoke-static "~Math;" "abs" "(F)F"
                                  (dex-sub-float (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")
                                    (java-field "downY"))) (dex-int-to-float (java-field "touchSlop")))))
            (progn
              (java-set-field "dragging" 1)
              (java-set-field "lastY" (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F"))
              (java-self "scrollStateChanged" this
                (dex-sget "~AbsListView$OnScrollListener;" "SCROLL_STATE_TOUCH_SCROLL" "I"))))
          (java-return (java-field "dragging"))
          case-6
          (java-return 0)))))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual this :self "isEnabled" "()Z")))
      (java-return (b2i (or
                          (dex-if-nez (dex-invoke-virtual this :self "isClickable" "()Z"))
                          (dex-if-nez (dex-invoke-virtual this :self "isLongClickable" "()Z"))))))
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual ev "~MotionEvent;" "getActionMasked" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((2) case-5) ((1) case-6) ((3) case-7) (:default case-8))
          case-3
          (java-set-field "downX" (dex-invoke-virtual ev "~MotionEvent;" "getX" "()F"))
          (java-set-field "downY" (let ((%value-4 (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")))
                                    (java-set-field "lastY" %value-4)
                                    %value-4))
          (java-set-field "dragging" 0)
          (java-return 1)
          case-5
          (when (and
                  (not (dex-if-nez (java-field "dragging")))
                  (dex-if-gtz (dex-cmpl-float
                                (dex-invoke-static "~Math;" "abs" "(F)F"
                                  (dex-sub-float (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")
                                    (java-field "downY"))) (dex-int-to-float (java-field "touchSlop")))))
            (progn
              (java-set-field "dragging" 1)
              (java-self "scrollStateChanged" this
                (dex-sget "~AbsListView$OnScrollListener;" "SCROLL_STATE_TOUCH_SCROLL" "I"))))
          (when (dex-if-nez (java-field "dragging"))
            (let ((dy (dex-float-to-int (dex-sub-float (java-field "lastY")
                                          (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")))))
              (when (dex-if-nez dy)
                (progn
                  (java-self "scrollListBy" this dy)
                  (java-set-field "lastY" (dex-sub-float (java-field "lastY") (dex-int-to-float dy)))))))
          (java-return 1)
          case-6
          (if (dex-if-nez (java-field "dragging"))
            (java-self "scrollStateChanged" this
              (dex-sget "~AbsListView$OnScrollListener;" "SCROLL_STATE_IDLE" "I"))
            (let ((position (java-self "pointToPosition" this
                              (dex-float-to-int (dex-invoke-virtual ev "~MotionEvent;" "getX" "()F"))
                              (dex-float-to-int (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")))))
              (when (and
                      (and
                        (dex-if-ne position (dex-sget "~AdapterView;" "INVALID_POSITION" "I"))
                        (dex-if-nez (java-field "mAdapter")))
                      (dex-if-nez (dex-invoke-interface (java-field "mAdapter") "~ListAdapter;" "isEnabled"
                                    "(I)Z" position)))
                (java-self "performItemClick" this
                  (dex-invoke-virtual this :self "getChildAt" "(I)~View;"
                    (dex-sub-int position (dex-iget this "~AdapterView;" "firstPosition" "I"))) position
                  (dex-invoke-interface (java-field "mAdapter") "~ListAdapter;" "getItemId" "(I)J" position)))))
          (java-set-field "dragging" 0)
          (java-return 1)
          case-7
          (when (dex-if-nez (java-field "dragging"))
            (java-self "scrollStateChanged" this
              (dex-sget "~AbsListView$OnScrollListener;" "SCROLL_STATE_IDLE" "I")))
          (java-set-field "dragging" 0)
          (java-return 1)
          case-8
          (java-return 1)))))
  (:method "scrollStateChanged" "(I)V" (state) (:private)
    (when (dex-if-nez (java-field "onScrollListener"))
      (dex-invoke-interface (java-field "onScrollListener") "~AbsListView$OnScrollListener;"
        "onScrollStateChanged" "(~AbsListView;I)V" this state)))
  (:method "pointToPosition" "(II)I" (x y) (:public)
    (let* ((i (dex-sub-int (dex-invoke-virtual this :self "getChildCount" "()I") 1)))
      (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
        (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
          (when (and
                  (and
                    (and
                      (and
                        (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                          (dex-sget "~View;" "VISIBLE" "I"))
                        (dex-if-ge x (dex-invoke-virtual c "~View;" "getLeft" "()I")))
                      (dex-if-lt x (dex-invoke-virtual c "~View;" "getRight" "()I")))
                    (dex-if-ge y (dex-invoke-virtual c "~View;" "getTop" "()I")))
                  (dex-if-lt y (dex-invoke-virtual c "~View;" "getBottom" "()I")))
            (java-return (dex-add-int (dex-iget this "~AdapterView;" "firstPosition" "I") i))))))
    (java-return (dex-sget "~AdapterView;" "INVALID_POSITION" "I")))
  (:method "pointToRowId" "(II)J" (x y) (:public)
    (let ((p (java-self "pointToPosition" this x y)))
      (java-return (if (and (dex-if-gez p) (dex-if-nez (java-field "mAdapter")))
                     (dex-invoke-interface (java-field "mAdapter") "~ListAdapter;" "getItemId" "(I)J" p)
                     (dex-sget-wide "~AdapterView;" "INVALID_ROW_ID" "J")))))
  (:method "generateDefaultLayoutParams" "()~ViewGroup$LayoutParams;" () (:protected)
    (java-return (java-new "~AbsListView$LayoutParams;" "(III)V"
                   (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")
                   (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I") 0)))
  (:method "generateLayoutParams" "(~ViewGroup$LayoutParams;)~ViewGroup$LayoutParams;" (p) (:protected)
    (java-return (java-new "~AbsListView$LayoutParams;" "(~ViewGroup$LayoutParams;)V" p)))
  (:method "generateLayoutParams" "(~AttributeSet;)~AbsListView$LayoutParams;" (attrs) (:public)
    (java-return (java-new "~AbsListView$LayoutParams;" "(~Context;~AttributeSet;)V"
                   (dex-invoke-virtual this :self "getContext" "()~Context;") attrs)))
  (:method "checkLayoutParams" "(~ViewGroup$LayoutParams;)Z" (p) (:protected)
    (java-return (b2i (dex-if-nez (dex-instance-of p "~AbsListView$LayoutParams;")))))
  (:method "beforeTextChanged" "(~CharSequence;III)V" (s start count after) (:public))
  (:method "onTextChanged" "(~CharSequence;III)V" (s start before count) (:public)
    :form
    (let ((f 0))
      (block method
        (when (and
                (dex-if-nez (java-field "textFilter"))
                (java-instance f "~Filterable;" (java-field "mAdapter")))
          (dex-invoke-virtual (dex-invoke-interface f "~Filterable;" "getFilter" "()~Filter;") "~Filter;"
            "filter" "(~CharSequence;~Filter$FilterListener;)V" s this)))))
  (:method "afterTextChanged" "(~Editable;)V" (s) (:public))
  (:method "onFilterComplete" "(I)V" (count) (:public))
  (:method "onGlobalLayout" "()V" () (:public))
  (:method "onTouchModeChanged" "(Z)V" (is-in-touch-mode) (:public))
  (:method "getListPaddingTop" "()I" () (:public)
    (java-return (dex-invoke-virtual this :self "getPaddingTop" "()I")))
  (:method "getListPaddingBottom" "()I" () (:public)
    (java-return (dex-invoke-virtual this :self "getPaddingBottom" "()I")))
  (:method "getListPaddingLeft" "()I" () (:public)
    (java-return (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
  (:method "getListPaddingRight" "()I" () (:public)
    (java-return (dex-invoke-virtual this :self "getPaddingRight" "()I")))
  (:get "isSelectedChildViewEnabled" "selectedChildViewEnabled")
  (:set "setSelectedChildViewEnabled" "selectedChildViewEnabled" selected-child-view-enabled)
  (:method "layoutChildren" "()V" () (:protected) (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "getAdapter" "()~Adapter;" "()~ListAdapter;")
  (:bridge "setAdapter" "(~Adapter;)V" "(~ListAdapter;)V")
  (:bridge "generateLayoutParams" "(~AttributeSet;)~ViewGroup$LayoutParams;"
    "(~AttributeSet;)~AbsListView$LayoutParams;"))
(java-class "~AbsListView$1;"
  (:super "~DataSetObserver;" :source t)
  (:field "this$0" "~AbsListView;" (:final :synthetic))
  (:method "<init>" "(~AbsListView;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~DataSetObserver;" "<init>" "()V"))
  (:method "onChanged" "()V" () (:public)
    (dex-invoke-virtual (java-field "this$0") "~AbsListView;" "updateEmptyStatus" "()V")
    (dex-invoke-virtual (java-field "this$0") "~AbsListView;" "requestLayout" "()V")
    (dex-invoke-virtual (java-field "this$0") "~AbsListView;" "invalidate" "()V"))
  (:method "onInvalidated" "()V" () (:public)
    (dex-invoke-virtual (java-field "this$0") "~AbsListView;" "updateEmptyStatus" "()V")
    (dex-invoke-virtual (java-field "this$0") "~AbsListView;" "requestLayout" "()V")
    (dex-invoke-virtual (java-field "this$0") "~AbsListView;" "invalidate" "()V")))
(java-class "~AbsListView$OnScrollListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AbsListView;")
  (:consts ("SCROLL_STATE_IDLE" 0) ("SCROLL_STATE_TOUCH_SCROLL" 1) ("SCROLL_STATE_FLING" 2))
  (:method "onScrollStateChanged" "(~AbsListView;I)V" (view scroll-state) (:public :abstract))
  (:method "onScroll" "(~AbsListView;III)V" (view first-visible-item visible-item-count total-item-count)
      (:public :abstract)))
(java-class "Landroid/widget/AbsListView$SelectionBoundsAdjuster;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AbsListView;")
  (:method "adjustListItemSelectionBounds" "(~Rect;)V" (bounds) (:public :abstract)))
(java-class "Landroid/widget/AbsListView$RecyclerListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AbsListView;")
  (:method "onMovedToScrapHeap" "(~View;)V" (view) (:public :abstract)))
(java-class "~AbsListView$LayoutParams;"
  (:super "~ViewGroup$LayoutParams;" :access (:public :static) :source t :outer "~AbsListView;")
  (:field "viewType" "I")
  (:super-init "(~Context;~AttributeSet;)V" (c attrs))
  (:super-init "(II)V" (w h))
  (:method "<init>" "(III)V" (w h view-type) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$LayoutParams;" "<init>" "(II)V" w h)
    (java-set-field "viewType" view-type))
  (:super-init "(~ViewGroup$LayoutParams;)V" (source)))
(java-class "~AbsSeekBar;"
  (:super "~ProgressBar;" :access (:public :abstract) :source t)
  (:field "thumb" "~Drawable;" (:private))
  (:fields "I" (:private) "thumbOffset" "keyProgressIncrement")
  (:field "splitTrack" "Z" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~ProgressBar;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "keyProgressIncrement" 1)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setClickable" "(Z)V" 1))
  (:method "setThumb" "(~Drawable;)V" (thumb) (:public)
    (when (and (dex-if-nez (java-field "thumb")) (dex-if-ne (java-field "thumb") thumb))
      (dex-invoke-virtual (java-field "thumb") "~Drawable;" "setCallback" "(~Drawable$Callback;)V" 0))
    (java-set-field "thumb" thumb)
    (when (dex-if-nez thumb)
      (progn
        (dex-invoke-virtual thumb "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (java-set-field "thumbOffset"
          (dex-div-int (dex-invoke-virtual thumb "~Drawable;" "getIntrinsicWidth" "()I") 2))
        (when (dex-if-nez (dex-invoke-virtual thumb "~Drawable;" "isStateful" "()Z"))
          (dex-invoke-virtual thumb "~Drawable;" "setState" "([I)Z"
            (dex-invoke-virtual this :self "getDrawableState" "()[I")))))
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getThumb" "thumb")
  (:get "getThumbOffset" "thumbOffset")
  (:method "setThumbOffset" "(I)V" (thumb-offset) (:public)
    (java-set-field "thumbOffset" thumb-offset)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:set "setSplitTrack" "splitTrack" split-track)
  (:get "getSplitTrack" "splitTrack")
  (:method "setKeyProgressIncrement" "(I)V" (increment) (:public)
    (java-set-field "keyProgressIncrement" (if (dex-if-ltz increment) (dex-neg-int increment) increment)))
  (:get "getKeyProgressIncrement" "keyProgressIncrement")
  (:method "setMax" "(I)V" (max) (:public :synchronized)
    (dex-invoke-super this "~ProgressBar;" "setMax" "(I)V" max)
    (let ((range (dex-sub-int (dex-invoke-virtual this :self "getMax" "()I")
                   (dex-invoke-virtual this :self "getMin" "()I"))))
      (when (or
              (dex-if-eqz (java-field "keyProgressIncrement"))
              (dex-if-gt (dex-div-int range (java-field "keyProgressIncrement")) 20))
        (java-self "setKeyProgressIncrement" this
          (dex-invoke-static "~Math;" "max" "(II)I" 1
            (dex-invoke-static "~Math;" "round" "(F)I"
              (dex-div-float (dex-int-to-float range) (dex-const-float #x41A00000))))))))
  (:method "verifyDrawable" "(~Drawable;)Z" (who) (:protected)
    (java-return (b2i (or
                        (dex-if-eq who (java-field "thumb"))
                        (dex-if-nez (dex-invoke-super this "~ProgressBar;" "verifyDrawable" "(~Drawable;)Z"
                                      who))))))
  (:method "drawableStateChanged" "()V" () (:protected)
    (dex-invoke-super this "~ProgressBar;" "drawableStateChanged" "()V")
    (when (and
            (and
              (dex-if-nez (java-field "thumb"))
              (dex-if-nez (dex-invoke-virtual (java-field "thumb") "~Drawable;" "isStateful" "()Z")))
            (dex-if-nez (dex-invoke-virtual (java-field "thumb") "~Drawable;" "setState" "([I)Z"
                          (dex-invoke-virtual this :self "getDrawableState" "()[I"))))
      (dex-invoke-virtual this :self "invalidateDrawable" "(~Drawable;)V" (java-field "thumb"))))
  (:method "jumpDrawablesToCurrentState" "()V" () (:public)
    (dex-invoke-super this "~ProgressBar;" "jumpDrawablesToCurrentState" "()V")
    (when (dex-if-nez (java-field "thumb"))
      (dex-invoke-virtual (java-field "thumb") "~Drawable;" "jumpToCurrentState" "()V")))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected :synchronized)
    (dex-invoke-super this "~ProgressBar;" "onDraw" "(~Canvas;)V" canvas)
    (when (dex-if-eqz (java-field "thumb")) (java-return))
    (let ((available (dex-add-int
                       (dex-sub-int
                         (dex-sub-int
                           (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
                             (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                           (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                         (dex-invoke-virtual (java-field "thumb") "~Drawable;" "getIntrinsicWidth" "()I"))
                       (dex-mul-int 2 (java-field "thumbOffset")))))
      (let ((x (dex-add-int
                 (dex-sub-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                   (java-field "thumbOffset"))
                 (dex-long-to-int (dex-div-long
                                    (dex-mul-long
                                      (dex-int-to-long (dex-invoke-virtual this :self "level" "(I)I"
                                                         (dex-invoke-virtual this :self "getProgress" "()I")))
                                      (dex-int-to-long (dex-invoke-static "~Math;" "max" "(II)I" 0 available)))
                                    (dex-int-to-long 10000))))))
        (let ((h (dex-invoke-virtual (java-field "thumb") "~Drawable;" "getIntrinsicHeight" "()I")))
          (let ((y (dex-div-int (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I") h) 2)))
            (dex-invoke-virtual (java-field "thumb") "~Drawable;" "setBounds" "(IIII)V" x y
              (dex-add-int x (dex-invoke-virtual (java-field "thumb") "~Drawable;" "getIntrinsicWidth" "()I"))
              (dex-add-int y h))
            (dex-invoke-virtual (java-field "thumb") "~Drawable;" "draw" "(~Canvas;)V" canvas))))))
  (:method "onStartTrackingTouch" "()V" () ())
  (:method "onStopTrackingTouch" "()V" () ())
  (:method "trackTouch" "(~MotionEvent;)V" (event) (:private)
    (let ((width (dex-sub-int
                   (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
                     (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                   (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
      (let ((scale (if (dex-if-gtz width)
                     (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                       (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 1)
                         (dex-div-float
                           (dex-sub-float (dex-invoke-virtual event "~MotionEvent;" "getX" "()F")
                             (dex-int-to-float (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
                           (dex-int-to-float width))))
                     (dex-int-to-float 0))))
        (dex-invoke-virtual this :self "setProgressInternal" "(IZ)Z"
          (dex-invoke-static "~Math;" "round" "(F)I"
            (dex-add-float (dex-int-to-float (dex-invoke-virtual this :self "getMin" "()I"))
              (dex-mul-float scale (dex-int-to-float (dex-sub-int
                                                       (dex-invoke-virtual this :self "getMax" "()I")
                                                       (dex-invoke-virtual this :self "getMin" "()I")))))) 1))))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (event) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual this :self "isEnabled" "()Z"))) (java-return 0))
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual event "~MotionEvent;" "getActionMasked" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((2) case-4) ((1) case-5) ((3) case-6) (:default case-7))
          case-3
          (dex-invoke-virtual this :self "setPressed" "(Z)V" 1)
          (java-self "onStartTrackingTouch" this)
          (java-self "trackTouch" this event)
          (when (dex-if-nez (dex-invoke-virtual this :self "getParent" "()~ViewParent;"))
            (dex-invoke-interface (dex-invoke-virtual this :self "getParent" "()~ViewParent;") "~ViewParent;"
              "requestDisallowInterceptTouchEvent" "(Z)V" 1))
          (return-from break-1)
          case-4
          (java-self "trackTouch" this event)
          (return-from break-1)
          case-5
          (java-self "trackTouch" this event)
          (java-self "onStopTrackingTouch" this)
          (dex-invoke-virtual this :self "setPressed" "(Z)V" 0)
          (dex-invoke-virtual this :self "performClick" "()Z")
          (return-from break-1)
          case-6
          (java-self "onStopTrackingTouch" this)
          (dex-invoke-virtual this :self "setPressed" "(Z)V" 0)
          (return-from break-1)
          case-7
          (return-from break-1))))
    (java-return 1))
  (:method "onKeyDown" "(I~KeyEvent;)Z" (key-code event) (:public)
    (when (dex-if-nez (dex-invoke-virtual this :self "isEnabled" "()Z"))
      (progn
        (when (or
                (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_DPAD_LEFT" "I"))
                (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_MINUS" "I")))
          (progn
            (dex-invoke-virtual this :self "setProgressInternal" "(IZ)Z"
              (dex-sub-int (dex-invoke-virtual this :self "getProgress" "()I")
                (java-field "keyProgressIncrement")) 1)
            (java-return 1)))
        (when (or
                (or
                  (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_DPAD_RIGHT" "I"))
                  (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_PLUS" "I")))
                (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_EQUALS" "I")))
          (progn
            (dex-invoke-virtual this :self "setProgressInternal" "(IZ)Z"
              (dex-add-int (dex-invoke-virtual this :self "getProgress" "()I")
                (java-field "keyProgressIncrement")) 1)
            (java-return 1)))))
    (java-return (dex-invoke-super this "~ProgressBar;" "onKeyDown" "(I~KeyEvent;)Z" key-code event)))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~AbsSpinner;"
  (:super "~AdapterView;" :access (:public :abstract) :source t)
  (:field "mAdapter" "~SpinnerAdapter;")
  (:field "observer" "~DataSetObserver;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~AdapterView;" "<init>" "(~Context;)V" context)
    (java-set-field "observer" (java-new "~AbsSpinner$1;" "(~AbsSpinner;)V" this)))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~AdapterView;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "observer" (java-new "~AbsSpinner$1;" "(~AbsSpinner;)V" this)))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~AdapterView;" "<init>" "(~Context;~AttributeSet;I)V" context attrs
      def-style-attr)
    (java-set-field "observer" (java-new "~AbsSpinner$1;" "(~AbsSpinner;)V" this)))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~AdapterView;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "observer" (java-new "~AbsSpinner$1;" "(~AbsSpinner;)V" this)))
  (:method "setAdapter" "(~SpinnerAdapter;)V" (adapter) (:public)
    (when (dex-if-nez (java-field "mAdapter"))
      (dex-invoke-interface (java-field "mAdapter") "~SpinnerAdapter;" "unregisterDataSetObserver"
        "(~DataSetObserver;)V" (java-field "observer")))
    (java-set-field "mAdapter" adapter)
    (when (dex-if-nez adapter)
      (dex-invoke-interface adapter "~SpinnerAdapter;" "registerDataSetObserver" "(~DataSetObserver;)V"
        (java-field "observer")))
    (dex-iput this "~AdapterView;" "selectedPosition" "I"
      (if (and
            (dex-if-nez adapter)
            (dex-if-gtz (dex-invoke-interface adapter "~SpinnerAdapter;" "getCount" "()I")))
        0
        (dex-sget "~AdapterView;" "INVALID_POSITION" "I")))
    (dex-invoke-virtual this :self "removeAllViewsInLayout" "()V")
    (dex-invoke-virtual this :self "updateEmptyStatus" "()V")
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "fireSelected" "()V"))
  (:method "dataChanged" "()V" () (:private)
    (let ((count (java-self "getCount" this)))
      (let ((old (dex-iget this "~AdapterView;" "selectedPosition" "I")))
        (if (dex-if-eqz count)
          (dex-iput this "~AdapterView;" "selectedPosition" "I"
            (dex-sget "~AdapterView;" "INVALID_POSITION" "I"))
          (when (or
                  (dex-if-ltz (dex-iget this "~AdapterView;" "selectedPosition" "I"))
                  (dex-if-ge (dex-iget this "~AdapterView;" "selectedPosition" "I") count))
            (dex-iput this "~AdapterView;" "selectedPosition" "I"
              (dex-invoke-static "~Math;" "max" "(II)I" 0
                (dex-invoke-static "~Math;" "min" "(II)I" (dex-sub-int count 1)
                  (dex-iget this "~AdapterView;" "selectedPosition" "I"))))))
        (dex-invoke-virtual this :self "updateEmptyStatus" "()V")
        (dex-invoke-virtual this :self "requestLayout" "()V")
        (dex-invoke-virtual this :self "invalidate" "()V")
        (when (dex-if-ne old (dex-iget this "~AdapterView;" "selectedPosition" "I"))
          (dex-invoke-virtual this :self "fireSelected" "()V")))))
  (:get "getAdapter" "mAdapter")
  (:method "getCount" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "mAdapter"))
                   (dex-invoke-interface (java-field "mAdapter") "~SpinnerAdapter;" "getCount" "()I")
                   0)))
  (:method "setSelection" "(I)V" (position) (:public)
    (dex-invoke-virtual this :self "setSelection" "(IZ)V" position 0))
  (:method "setSelection" "(IZ)V" (position animate) (:public)
    (when (or
            (or (dex-if-ltz position) (dex-if-ge position (java-self "getCount" this)))
            (dex-if-eq position (dex-iget this "~AdapterView;" "selectedPosition" "I")))
      (java-return))
    (dex-iput this "~AdapterView;" "selectedPosition" "I" position)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V")
    (dex-invoke-virtual this :self "fireSelected" "()V"))
  (:method "getSelectedView" "()~View;" () (:public)
    (java-return (if (dex-if-gtz (dex-invoke-virtual this :self "getChildCount" "()I"))
                   (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)
                   0)))
  (:method "pointToPosition" "(II)I" (x y) (:public)
    (let ((c (java-self "getSelectedView" this)))
      (java-return (if (and
                         (and
                           (and
                             (and
                               (dex-if-nez c)
                               (dex-if-ge x (dex-invoke-virtual c "~View;" "getLeft" "()I")))
                             (dex-if-lt x (dex-invoke-virtual c "~View;" "getRight" "()I")))
                           (dex-if-ge y (dex-invoke-virtual c "~View;" "getTop" "()I")))
                         (dex-if-lt y (dex-invoke-virtual c "~View;" "getBottom" "()I")))
                     (dex-iget this "~AdapterView;" "selectedPosition" "I")
                     (dex-sget "~AdapterView;" "INVALID_POSITION" "I")))))
  (:method "selectedItemView" "()~View;" () ()
    (let ((old (if (dex-if-gtz (dex-invoke-virtual this :self "getChildCount" "()I"))
                 (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)
                 0)))
      (dex-invoke-virtual this :self "removeAllViewsInLayout" "()V")
      (when (or
              (or
                (dex-if-eqz (java-field "mAdapter"))
                (dex-if-ltz (dex-iget this "~AdapterView;" "selectedPosition" "I")))
              (dex-if-ge (dex-iget this "~AdapterView;" "selectedPosition" "I")
                (dex-invoke-interface (java-field "mAdapter") "~SpinnerAdapter;" "getCount" "()I")))
        (java-return 0))
      (let ((v (dex-invoke-interface (java-field "mAdapter") "~SpinnerAdapter;" "getView"
                 "(I~View;~ViewGroup;)~View;" (dex-iget this "~AdapterView;" "selectedPosition" "I") old this)))
        (let ((lp (dex-invoke-virtual v "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;")))
          (dex-invoke-virtual this :self "addViewInLayout" "(~View;I~ViewGroup$LayoutParams;Z)Z" v 0
            (if (dex-if-nez lp) lp (java-self "generateDefaultLayoutParams" this)) 1)
          (java-return v)))))
  (:method "generateDefaultLayoutParams" "()~ViewGroup$LayoutParams;" () (:protected)
    (java-return (java-new "~ViewGroup$LayoutParams;" "(II)V"
                   (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")
                   (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I"))))
  (:method "onSaveInstanceState" "()~Parcelable;" () (:public)
    (java-return (java-new "~AbsSpinner$SavedState;" "(~Parcelable;I)V"
                   (dex-invoke-super this "~AdapterView;" "onSaveInstanceState" "()~Parcelable;")
                   (dex-iget this "~AdapterView;" "selectedPosition" "I"))))
  (:method "onRestoreInstanceState" "(~Parcelable;)V" (state) (:public)
    :form
    (let ((s 0))
      (block method
        (when (not (java-instance s "~AbsSpinner$SavedState;" state))
          (progn
            (dex-invoke-super this "~AdapterView;" "onRestoreInstanceState" "(~Parcelable;)V" state)
            (java-return)))
        (dex-invoke-super this "~AdapterView;" "onRestoreInstanceState" "(~Parcelable;)V"
          (dex-invoke-virtual s "~AbsSpinner$SavedState;" "getSuperState" "()~Parcelable;"))
        (when (dex-if-gez (dex-iget s "~AbsSpinner$SavedState;" "position" "I"))
          (dex-invoke-virtual this :self "setSelection" "(I)V"
            (dex-iget s "~AbsSpinner$SavedState;" "position" "I"))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "getAdapter" "()~Adapter;" "()~SpinnerAdapter;")
  (:bridge "setAdapter" "(~Adapter;)V" "(~SpinnerAdapter;)V"))
(java-class "~AbsSpinner$1;"
  (:super "~DataSetObserver;" :source t)
  (:field "this$0" "~AbsSpinner;" (:final :synthetic))
  (:method "<init>" "(~AbsSpinner;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~DataSetObserver;" "<init>" "()V"))
  (:method "onChanged" "()V" () (:public)
    (dex-invoke-direct (java-field "this$0") "~AbsSpinner;" "dataChanged" "()V"))
  (:method "onInvalidated" "()V" () (:public)
    (dex-invoke-direct (java-field "this$0") "~AbsSpinner;" "dataChanged" "()V")))
(java-class "~AbsSpinner$SavedState;"
  (:super "~View$BaseSavedState;" :access (:static) :source t :outer "~AbsSpinner;")
  (:field "position" "I" (:final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~Parcelable;I)V" (super-state position) (:constructor)
    (dex-invoke-direct this "~View$BaseSavedState;" "<init>" "(~Parcelable;)V" super-state)
    (java-set-field "position" position))
  (:method "<init>" "(~Parcel;)V" (in) (:constructor)
    (dex-invoke-direct this "~View$BaseSavedState;" "<init>" "(~Parcel;)V" in)
    (java-set-field "position" (dex-invoke-virtual in "~Parcel;" "readInt" "()I")))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-super this "~View$BaseSavedState;" "writeToParcel" "(~Parcel;I)V" out flags)
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "position")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~AbsSpinner$SavedState$1;" "()V"))))
(java-class "~AbsSpinner$SavedState$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~AbsSpinner$SavedState;" (in) (:public)
    (java-return (java-new "~AbsSpinner$SavedState;" "(~Parcel;)V" in)))
  (:method "newArray" "(I)[~AbsSpinner$SavedState;" (size) (:public)
    (java-return (dex-new-array "[~AbsSpinner$SavedState;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~AbsSpinner$SavedState;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~AbsSpinner$SavedState;"))
(java-class "~Adapter;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:consts ("IGNORE_ITEM_VIEW_TYPE" -1) ("NO_SELECTION" -2147483648))
  (:method "registerDataSetObserver" "(~DataSetObserver;)V" (observer) (:public :abstract))
  (:method "unregisterDataSetObserver" "(~DataSetObserver;)V" (observer) (:public :abstract))
  (:method "getCount" "()I" () (:public :abstract))
  (:method "getItem" "(I)~Object;" (position) (:public :abstract))
  (:method "getItemId" "(I)J" (position) (:public :abstract))
  (:method "hasStableIds" "()Z" () (:public :abstract))
  (:method "getView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public :abstract))
  (:method "getItemViewType" "(I)I" (position) (:public :abstract))
  (:method "getViewTypeCount" "()I" () (:public :abstract))
  (:method "isEmpty" "()Z" () (:public :abstract))
  (:method "getAutofillOptions" "()[~CharSequence;" () (:public) (java-return 0)))
(java-class "~AdapterView;"
  (:super "~ViewGroup;" :access (:public :abstract) :source t)
  (:consts ("ITEM_VIEW_TYPE_IGNORE" -1) ("ITEM_VIEW_TYPE_HEADER_OR_FOOTER" -2) ("INVALID_POSITION" -1))
  (:field "INVALID_ROW_ID" "J" (:public :static :final) -9223372036854775808)
  (:field "firstPosition" "I")
  (:field "selectedPosition" "I")
  (:field "emptyView" "~View;" (:private))
  (:field "onItemClickListener" "~AdapterView$OnItemClickListener;" (:private))
  (:field "onItemLongClickListener" "~AdapterView$OnItemLongClickListener;" (:private))
  (:field "onItemSelectedListener" "~AdapterView$OnItemSelectedListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;)V" context)
    (java-set-field "selectedPosition" (java-sget "INVALID_POSITION")))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "selectedPosition" (java-sget "INVALID_POSITION")))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;I)V" context attrs def-style-attr)
    (java-set-field "selectedPosition" (java-sget "INVALID_POSITION")))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "selectedPosition" (java-sget "INVALID_POSITION")))
  (:method "getAdapter" "()~Adapter;" () (:public :abstract))
  (:method "setAdapter" "(~Adapter;)V" (adapter) (:public :abstract))
  (:method "getSelectedView" "()~View;" () (:public :abstract))
  (:method "setSelection" "(I)V" (position) (:public :abstract))
  (:set "setOnItemClickListener" "onItemClickListener" listener)
  (:get "getOnItemClickListener" "onItemClickListener" (:public :final))
  (:method "performItemClick" "(~View;IJ)Z" (view position id) (:public)
    (when (dex-if-eqz (java-field "onItemClickListener")) (java-return 0))
    (dex-invoke-virtual this :self "playSoundEffect" "(I)V" (dex-sget "~SoundEffectConstants;" "CLICK" "I"))
    (dex-invoke-interface (java-field "onItemClickListener") "~AdapterView$OnItemClickListener;" "onItemClick"
      "(~AdapterView;~View;IJ)V" this view position id)
    (java-return 1))
  (:method "setOnItemLongClickListener" "(~AdapterView$OnItemLongClickListener;)V" (listener) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual this :self "isLongClickable" "()Z")))
      (dex-invoke-virtual this :self "setLongClickable" "(Z)V" 1))
    (java-set-field "onItemLongClickListener" listener))
  (:get "getOnItemLongClickListener" "onItemLongClickListener" (:public :final))
  (:set "setOnItemSelectedListener" "onItemSelectedListener" listener)
  (:get "getOnItemSelectedListener" "onItemSelectedListener" (:public :final))
  (:method "fireSelected" "()V" () ()
    (when (dex-if-eqz (java-field "onItemSelectedListener")) (java-return))
    (if (and
          (dex-if-gez (java-field "selectedPosition"))
          (dex-if-lt (java-field "selectedPosition") (java-self "getCount" this)))
      (let ((v (java-self "getSelectedView" this)))
        (dex-invoke-interface (java-field "onItemSelectedListener") "~AdapterView$OnItemSelectedListener;"
          "onItemSelected" "(~AdapterView;~View;IJ)V" this v (java-field "selectedPosition")
          (dex-invoke-interface (java-self "getAdapter" this) "~Adapter;" "getItemId" "(I)J"
            (java-field "selectedPosition"))))
      (dex-invoke-interface (java-field "onItemSelectedListener") "~AdapterView$OnItemSelectedListener;"
        "onNothingSelected" "(~AdapterView;)V" this)))
  (:method "addView" "(~View;)V" (child) (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "addView(View) is not supported in AdapterView"))))
  (:method "addView" "(~View;I)V" (child index) (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "addView(View, int) is not supported in AdapterView"))))
  (:method "addView" "(~View;~ViewGroup$LayoutParams;)V" (child params) (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "addView(View, LayoutParams) is not supported in AdapterView"))))
  (:method "addView" "(~View;I~ViewGroup$LayoutParams;)V" (child index params) (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "addView(View, int, LayoutParams) is not supported in AdapterView"))))
  (:method "removeView" "(~View;)V" (child) (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "removeView(View) is not supported in AdapterView"))))
  (:method "removeViewAt" "(I)V" (index) (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "removeViewAt(int) is not supported in AdapterView"))))
  (:method "removeAllViews" "()V" () (:public)
    (dex-throw (java-new "~UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "removeAllViews() is not supported in AdapterView"))))
  (:method "setOnClickListener" "(~View$OnClickListener;)V" (l) (:public)
    (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                 (dex-const-string
                   "Don't call setOnClickListener for an AdapterView. You probably want setOnItemClickListener instead"))))
  (:get "getSelectedItemPosition" "selectedPosition")
  (:method "getSelectedItemId" "()J" () (:public)
    (let ((a (java-self "getAdapter" this)))
      (java-return (if (and
                         (and (dex-if-nez a) (dex-if-gez (java-field "selectedPosition")))
                         (dex-if-lt (java-field "selectedPosition")
                           (dex-invoke-interface a "~Adapter;" "getCount" "()I")))
                     (dex-invoke-interface a "~Adapter;" "getItemId" "(I)J" (java-field "selectedPosition"))
                     (java-sget "INVALID_ROW_ID")))))
  (:method "getSelectedItem" "()~Object;" () (:public)
    (let ((a (java-self "getAdapter" this)))
      (java-return (if (and
                         (and (dex-if-nez a) (dex-if-gez (java-field "selectedPosition")))
                         (dex-if-lt (java-field "selectedPosition")
                           (dex-invoke-interface a "~Adapter;" "getCount" "()I")))
                     (dex-invoke-interface a "~Adapter;" "getItem" "(I)~Object;"
                       (java-field "selectedPosition"))
                     0))))
  (:method "getCount" "()I" () (:public)
    (let ((a (java-self "getAdapter" this)))
      (java-return (if (dex-if-nez a) (dex-invoke-interface a "~Adapter;" "getCount" "()I") 0))))
  (:method "getPositionForView" "(~View;)I" (view) (:public)
    :form
    (let ((pv 0))
      (block method
        (let ((v view))
          (let* ((p (dex-invoke-virtual v "~View;" "getParent" "()~ViewParent;")))
            (java-loop ((dex-if-ne p this)
                        (setq p (dex-invoke-virtual v "~View;" "getParent" "()~ViewParent;")))
              (when (not (java-instance pv "~View;" p)) (java-return (java-sget "INVALID_POSITION")))
              (setq v pv)))
          (let ((i (dex-invoke-virtual this :self "indexOfChild" "(~View;)I" v)))
            (java-return (if (dex-if-gez i)
                           (dex-add-int (java-field "firstPosition") i)
                           (java-sget "INVALID_POSITION"))))))))
  (:get "getFirstVisiblePosition" "firstPosition")
  (:method "getLastVisiblePosition" "()I" () (:public)
    (java-return (dex-sub-int
                   (dex-add-int (java-field "firstPosition")
                     (dex-invoke-virtual this :self "getChildCount" "()I")) 1)))
  (:method "getItemAtPosition" "(I)~Object;" (position) (:public)
    (let ((a (java-self "getAdapter" this)))
      (java-return (if (or (dex-if-eqz a) (dex-if-ltz position))
                     0
                     (dex-invoke-interface a "~Adapter;" "getItem" "(I)~Object;" position)))))
  (:method "getItemIdAtPosition" "(I)J" (position) (:public)
    (let ((a (java-self "getAdapter" this)))
      (java-return (if (or (dex-if-eqz a) (dex-if-ltz position))
                     (java-sget "INVALID_ROW_ID")
                     (dex-invoke-interface a "~Adapter;" "getItemId" "(I)J" position)))))
  (:method "setEmptyView" "(~View;)V" (empty-view) (:public)
    (java-set-field "emptyView" empty-view)
    (java-self "updateEmptyStatus" this))
  (:get "getEmptyView" "emptyView")
  (:method "updateEmptyStatus" "()V" () ()
    (let ((a (java-self "getAdapter" this)))
      (let ((empty (b2i (or (dex-if-eqz a) (dex-if-nez (dex-invoke-interface a "~Adapter;" "isEmpty" "()Z"))))))
        (when (dex-if-eqz (java-field "emptyView"))
          (progn
            (dex-invoke-virtual this :self "setVisibility" "(I)V" (dex-sget "~View;" "VISIBLE" "I"))
            (java-return)))
        (dex-invoke-virtual (java-field "emptyView") "~View;" "setVisibility" "(I)V"
          (if (dex-if-nez empty) (dex-sget "~View;" "VISIBLE" "I") (dex-sget "~View;" "GONE" "I")))
        (dex-invoke-virtual this :self "setVisibility" "(I)V"
          (if (dex-if-nez empty) (dex-sget "~View;" "GONE" "I") (dex-sget "~View;" "VISIBLE" "I"))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~AdapterView$OnItemClickListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AdapterView;")
  (:method "onItemClick" "(~AdapterView;~View;IJ)V" (parent view position id) (:public :abstract)))
(java-class "~AdapterView$OnItemLongClickListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AdapterView;")
  (:method "onItemLongClick" "(~AdapterView;~View;IJ)Z" (parent view position id) (:public :abstract)))
(java-class "~AdapterView$OnItemSelectedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AdapterView;")
  (:method "onItemSelected" "(~AdapterView;~View;IJ)V" (parent view position id) (:public :abstract))
  (:method "onNothingSelected" "(~AdapterView;)V" (parent) (:public :abstract)))
(java-class "~ArrayAdapter;"
  (:super "~BaseAdapter;" :interfaces ("~Filterable;" "~ThemedSpinnerAdapter;") :access (:public) :source t)
  (:field "lock" "~Object;" (:private :final))
  (:field "context" "~Context;" (:private :final))
  (:field "resource" "I" (:private :final))
  (:field "dropDownResource" "I" (:private))
  (:field "fieldId" "I" (:private :final))
  (:field "objects" "~List;" (:private))
  (:field "originalValues" "~ArrayList;" (:private))
  (:field "notifyOnChange" "Z" (:private))
  (:field "dropDownTheme" "~Resources$Theme;" (:private))
  (:field "filter" "~ArrayAdapter$ArrayFilter;" (:private))
  (:method "<init>" "(~Context;I)V" (context resource) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;II~List;)V" context resource 0
      (java-new "~ArrayList;" "()V")))
  (:method "<init>" "(~Context;II)V" (context resource text-view-resource-id) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;II~List;)V" context resource text-view-resource-id
      (java-new "~ArrayList;" "()V")))
  (:method "<init>" "(~Context;I[~Object;)V" (context resource objects) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;II~List;)V" context resource 0
      (dex-invoke-static "~Arrays;" "asList" "([~Object;)~List;" objects)))
  (:method "<init>" "(~Context;II[~Object;)V" (context resource text-view-resource-id objects)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;II~List;)V" context resource text-view-resource-id
      (dex-invoke-static "~Arrays;" "asList" "([~Object;)~List;" objects)))
  (:method "<init>" "(~Context;I~List;)V" (context resource objects) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;II~List;)V" context resource 0 objects))
  (:method "<init>" "(~Context;II~List;)V" (context resource text-view-resource-id objects)
      (:public :constructor)
    (dex-invoke-direct this "~BaseAdapter;" "<init>" "()V")
    (java-set-field "lock" (java-new "~Object;" "()V"))
    (java-set-field "notifyOnChange" 1)
    (java-set-field "context" context)
    (java-set-field "resource"
      (let ((%value-1 resource)) (java-set-field "dropDownResource" %value-1) %value-1))
    (java-set-field "fieldId" text-view-resource-id)
    (java-set-field "objects" objects))
  (:method "target" "()~List;" () (:private)
    (java-return (if (dex-if-nez (java-field "originalValues"))
                   (java-field "originalValues")
                   (java-field "objects"))))
  (:method "add" "(~Object;)V" (object) (:public)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-interface (java-self "target" this) "~List;" "add" "(~Object;)Z" object)
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "addAll" "(~Collection;)V" (collection) (:public)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-interface (java-self "target" this) "~List;" "addAll" "(~Collection;)Z" collection)
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "addAll" "([~Object;)V" (items) (:public :varargs)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-static "~Collections;" "addAll" "(~Collection;[~Object;)Z" (java-self "target" this) items)
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "insert" "(~Object;I)V" (object index) (:public)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-interface (java-self "target" this) "~List;" "add" "(I~Object;)V" index object)
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "remove" "(~Object;)V" (object) (:public)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-interface (java-self "target" this) "~List;" "remove" "(~Object;)Z" object)
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "clear" "()V" () (:public)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-interface (java-self "target" this) "~List;" "clear" "()V")
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "sort" "(~Comparator;)V" (comparator) (:public)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-static "~Collections;" "sort" "(~List;~Comparator;)V" (java-self "target" this) comparator)
        (dex-monitor-exit %monitor-1)))
    (java-self "changed" this))
  (:method "changed" "()V" () (:private)
    (when (dex-if-nez (java-field "notifyOnChange")) (java-self "notifyDataSetChanged" this)))
  (:method "notifyDataSetChanged" "()V" () (:public)
    (dex-invoke-super this "~BaseAdapter;" "notifyDataSetChanged" "()V")
    (java-set-field "notifyOnChange" 1))
  (:set "setNotifyOnChange" "notifyOnChange" notify-on-change)
  (:get "getContext" "context")
  (:method "getCount" "()I" () (:public)
    (java-return (dex-invoke-interface (java-field "objects") "~List;" "size" "()I")))
  (:method "getItem" "(I)~Object;" (position) (:public)
    (java-return (dex-invoke-interface (java-field "objects") "~List;" "get" "(I)~Object;" position)))
  (:method "getPosition" "(~Object;)I" (item) (:public)
    (java-return (dex-invoke-interface (java-field "objects") "~List;" "indexOf" "(~Object;)I" item)))
  (:method "getItemId" "(I)J" (position) (:public) (java-return (dex-int-to-long position)))
  (:method "getView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public)
    (java-return (java-self "createView" this
                   (dex-invoke-static "~LayoutInflater;" "from" "(~Context;)~LayoutInflater;"
                     (java-field "context")) position convert-view parent (java-field "resource"))))
  (:method "createView" "(~LayoutInflater;I~View;~ViewGroup;I)~View;"
      (inflater position convert-view parent res) (:private)
    :form
    (let ((cs 0))
      (block method
        (let ((view (if (dex-if-nez convert-view)
                      convert-view
                      (dex-invoke-virtual inflater "~LayoutInflater;" "inflate" "(I~ViewGroup;Z)~View;" res
                        parent 0))))
          (let ((text 0))
            (dex-try
              (setq text (if (dex-if-eqz (java-field "fieldId"))
                           (dex-check-cast "~TextView;" view)
                           (dex-check-cast "~TextView;"
                             (dex-invoke-virtual view "~View;" "findViewById" "(I)~View;"
                               (java-field "fieldId")))))
              (:catch ("Ljava/lang/ClassCastException;") e
                (dex-throw (java-new "~IllegalStateException;" "(~String;~Throwable;)V"
                             (dex-const-string "ArrayAdapter requires the resource ID to be a TextView") e))))
            (when (dex-if-eqz text)
              (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                           (java-string "Failed to find view with ID " ("I" (java-field "fieldId"))
                             " in item layout"))))
            (let ((item (java-self "getItem" this position)))
              (dex-invoke-virtual text "~TextView;" "setText" "(~CharSequence;)V"
                (if (java-instance cs "~CharSequence;" item)
                  cs
                  (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;" item)))
              (java-return view)))))))
  (:set "setDropDownViewResource" "dropDownResource" resource)
  (:set "setDropDownViewTheme" "dropDownTheme" theme)
  (:get "getDropDownViewTheme" "dropDownTheme")
  (:method "getDropDownView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public)
    (let ((c (if (dex-if-nez (java-field "dropDownTheme"))
               (java-new "Landroid/view/ContextThemeWrapper;" "(~Context;~Resources$Theme;)V"
                 (java-field "context") (java-field "dropDownTheme"))
               (java-field "context"))))
      (java-return (java-self "createView" this
                     (dex-invoke-static "~LayoutInflater;" "from" "(~Context;)~LayoutInflater;" c) position
                     convert-view parent (java-field "dropDownResource")))))
  (:method "createFromResource" "(~Context;II)~ArrayAdapter;" (context text-array-res-id text-view-res-id)
      (:public :static)
    (java-return (java-new :self "(~Context;II~List;)V" context text-view-res-id 0
                   (java-new "~ArrayList;" "(~Collection;)V"
                     (dex-invoke-static "~Arrays;" "asList" "([~Object;)~List;"
                       (dex-invoke-virtual
                         (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;") "~Resources;"
                         "getTextArray" "(I)[~CharSequence;" text-array-res-id))))))
  (:method "getFilter" "()~Filter;" () (:public)
    (when (dex-if-eqz (java-field "filter"))
      (java-set-field "filter" (java-new "~ArrayAdapter$ArrayFilter;" "(~ArrayAdapter;)V" this)))
    (java-return (java-field "filter")))
  (:method "getAutofillOptions" "()[~CharSequence;" () (:public)
    (let ((explicit (dex-invoke-super this "~BaseAdapter;" "getAutofillOptions" "()[~CharSequence;")))
      (when (dex-if-nez explicit) (java-return explicit))
      (when (dex-if-nez (dex-invoke-interface (java-field "objects") "~List;" "isEmpty" "()Z"))
        (java-return 0))
      (let ((options (dex-new-array "[~CharSequence;"
                       (dex-invoke-interface (java-field "objects") "~List;" "size" "()I"))))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-array-length options)) (setq i (dex-add-int i 1)))
            (let* ((%array-3 options) (%index-4 i))
              (dex-aput-object %array-3 %index-4
                (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;"
                  (dex-invoke-interface (java-field "objects") "~List;" "get" "(I)~Object;" i))))))
        (java-return options)))))
(java-class "~ArrayAdapter$ArrayFilter;"
  (:super "~Filter;" :access (:private :final) :source t :outer "~ArrayAdapter;")
  (:field "this$0" "~ArrayAdapter;" (:final :synthetic))
  (:method "<init>" "(~ArrayAdapter;)V" (%outer) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Filter;" "<init>" "()V"))
  (:method "performFiltering" "(~CharSequence;)~Filter$FilterResults;" (prefix) (:protected)
    (let ((results (java-new "~Filter$FilterResults;" "()V")))
      (let ((values 0))
        (let ((%monitor-1 (dex-iget-object (java-field "this$0") "~ArrayAdapter;" "lock" "~Object;")))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (when (dex-if-eqz (dex-iget-object (java-field "this$0") "~ArrayAdapter;" "originalValues"
                                  "~ArrayList;"))
                (let* ((%object-2 (java-field "this$0")))
                  (dex-iput-object %object-2 "~ArrayAdapter;" "originalValues" "~ArrayList;"
                    (java-new "~ArrayList;" "(~Collection;)V"
                      (dex-iget-object (java-field "this$0") "~ArrayAdapter;" "objects" "~List;")))))
              (setq values (java-new "~ArrayList;" "(~Collection;)V"
                             (dex-iget-object (java-field "this$0") "~ArrayAdapter;" "originalValues"
                               "~ArrayList;"))))
            (dex-monitor-exit %monitor-1)))
        (when (or
                (dex-if-eqz prefix)
                (dex-if-eqz (dex-invoke-interface prefix "~CharSequence;" "length" "()I")))
          (progn
            (dex-iput-object results "~Filter$FilterResults;" "values" "~Object;" values)
            (dex-iput results "~Filter$FilterResults;" "count" "I"
              (dex-invoke-virtual values "~ArrayList;" "size" "()I"))
            (java-return results)))
        (let ((p (dex-invoke-virtual (dex-invoke-interface prefix "~CharSequence;" "toString" "()~String;")
                   "~String;" "toLowerCase" "(~Locale;)~String;"
                   (dex-sget-object "~Locale;" "ROOT" "~Locale;"))))
          (let ((kept (java-new "~ArrayList;" "()V")))
            (java-for-each (v "~ArrayList;" values :by dex-invoke-virtual)
              (let ((text (dex-invoke-virtual (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;" v)
                            "~String;" "toLowerCase" "(~Locale;)~String;"
                            (dex-sget-object "~Locale;" "ROOT" "~Locale;"))))
                (when (dex-if-nez (dex-invoke-virtual text "~String;" "startsWith" "(~String;)Z" p))
                  (progn (dex-invoke-virtual kept "~ArrayList;" "add" "(~Object;)Z" v) (return-from continue)))
                (java-for-each (word "[~String;" (dex-invoke-virtual text "~String;" "split"
                                                   "(~String;)[~String;" (dex-const-string " ")))
                  (when (dex-if-nez (dex-invoke-virtual word "~String;" "startsWith" "(~String;)Z" p))
                    (progn (dex-invoke-virtual kept "~ArrayList;" "add" "(~Object;)Z" v) (return-from break))))))
            (dex-iput-object results "~Filter$FilterResults;" "values" "~Object;" kept)
            (dex-iput results "~Filter$FilterResults;" "count" "I"
              (dex-invoke-virtual kept "~ArrayList;" "size" "()I"))
            (java-return results))))))
  (:method "publishResults" "(~CharSequence;~Filter$FilterResults;)V" (constraint results) (:protected)
    (let* ((%object-1 (java-field "this$0")))
      (dex-iput-object %object-1 "~ArrayAdapter;" "objects" "~List;"
        (dex-check-cast "~List;" (dex-iget-object results "~Filter$FilterResults;" "values" "~Object;"))))
    (if (dex-if-gtz (dex-iget results "~Filter$FilterResults;" "count" "I"))
      (dex-invoke-virtual (java-field "this$0") "~ArrayAdapter;" "notifyDataSetChanged" "()V")
      (dex-invoke-virtual (java-field "this$0") "~ArrayAdapter;" "notifyDataSetInvalidated" "()V"))))
(java-class "~AutoCompleteTextView;"
  (:super "~EditText;" :interfaces ("~Filter$FilterListener;") :access (:public) :source t)
  (:field "adapter" "~ListAdapter;" (:private))
  (:field "filter" "~Filter;" (:private))
  (:fields "I" (:private) "threshold" "dropDownWidth" "dropDownHeight" "dropDownHorizontalOffset"
    "dropDownVerticalOffset" "listSelection")
  (:fields "Z" (:private) "popupShowing" "blockCompletion")
  (:field "completionHint" "~CharSequence;" (:private))
  (:field "dropDownBackground" "~Drawable;" (:private))
  (:field "itemClickListener" "~AdapterView$OnItemClickListener;" (:private))
  (:field "itemSelectedListener" "~AdapterView$OnItemSelectedListener;" (:private))
  (:field "dismissListener" "~AutoCompleteTextView$OnDismissListener;" (:private))
  (:field "validator" "~AutoCompleteTextView$Validator;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II~Resources$Theme;)V" context attrs
      def-style-attr def-style-res 0))
  (:method "<init>" "(~Context;~AttributeSet;II~Resources$Theme;)V"
      (context attrs def-style-attr def-style-res popup-theme) (:public :constructor)
    (dex-invoke-direct this "~EditText;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "threshold" 2)
    (java-set-field "dropDownWidth" -2)
    (java-set-field "dropDownHeight" -2)
    (java-set-field "listSelection" (dex-sget "~AdapterView;" "INVALID_POSITION" "I"))
    (dex-invoke-virtual this :self "addTextChangedListener" "(~TextWatcher;)V"
      (java-new "~AutoCompleteTextView$1;" "(~AutoCompleteTextView;)V" this)))
  (:method "doAfterTextChanged" "()V" () (:private)
    (when (dex-if-nez (java-field "blockCompletion")) (java-return))
    (if (dex-if-nez (java-self "enoughToFilter" this))
      (when (dex-if-nez (java-field "filter"))
        (java-self "performFiltering" this (dex-invoke-virtual this :self "getText" "()~Editable;") 0))
      (java-self "dismissDropDown" this)))
  (:method "setAdapter" "(~ListAdapter;)V" (adapter) (:public)
    (java-set-field "adapter" adapter)
    (java-set-field "filter" (if (dex-if-nez adapter)
                               (dex-invoke-interface adapter "~ListAdapter;" "getFilter" "()~Filter;")
                               0)))
  (:get "getAdapter" "adapter")
  (:get "getFilter" "filter" (:protected))
  (:method "setThreshold" "(I)V" (threshold) (:public)
    (java-set-field "threshold" (if (dex-if-lez threshold) 1 threshold)))
  (:get "getThreshold" "threshold")
  (:method "enoughToFilter" "()Z" () (:public)
    (java-return (b2i (dex-if-ge
                        (dex-invoke-interface (dex-invoke-virtual this :self "getText" "()~Editable;")
                          "~Editable;" "length" "()I") (java-field "threshold")))))
  (:method "performFiltering" "(~CharSequence;I)V" (text key-code) (:protected)
    (dex-invoke-virtual (java-field "filter") "~Filter;" "filter" "(~CharSequence;~Filter$FilterListener;)V"
      text this))
  (:method "onFilterComplete" "(I)V" (count) (:public)
    (if (and
          (and (dex-if-gtz count) (dex-if-nez (java-self "enoughToFilter" this)))
          (dex-if-nez (dex-invoke-virtual this :self "hasFocus" "()Z")))
      (java-self "showDropDown" this)
      (java-self "dismissDropDown" this)))
  (:method "showDropDown" "()V" () (:public) (java-set-field "popupShowing" 1))
  (:method "dismissDropDown" "()V" () (:public)
    (when (not (dex-if-nez (java-field "popupShowing"))) (java-return))
    (java-set-field "popupShowing" 0)
    (when (dex-if-nez (java-field "dismissListener"))
      (dex-invoke-interface (java-field "dismissListener") "~AutoCompleteTextView$OnDismissListener;"
        "onDismiss" "()V")))
  (:get "isPopupShowing" "popupShowing")
  (:set "setOnItemClickListener" "itemClickListener" l)
  (:get "getOnItemClickListener" "itemClickListener")
  (:set "setOnItemSelectedListener" "itemSelectedListener" l)
  (:get "getOnItemSelectedListener" "itemSelectedListener")
  (:set "setOnDismissListener" "dismissListener" dismiss-listener)
  (:set "setCompletionHint" "completionHint" hint)
  (:get "getCompletionHint" "completionHint")
  (:get "getDropDownWidth" "dropDownWidth")
  (:set "setDropDownWidth" "dropDownWidth" width)
  (:get "getDropDownHeight" "dropDownHeight")
  (:set "setDropDownHeight" "dropDownHeight" height)
  (:set "setDropDownHorizontalOffset" "dropDownHorizontalOffset" offset)
  (:get "getDropDownHorizontalOffset" "dropDownHorizontalOffset")
  (:set "setDropDownVerticalOffset" "dropDownVerticalOffset" offset)
  (:get "getDropDownVerticalOffset" "dropDownVerticalOffset")
  (:set "setDropDownBackgroundDrawable" "dropDownBackground" d)
  (:method "setDropDownBackgroundResource" "(I)V" (id) (:public)
    (java-set-field "dropDownBackground"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" id)))
  (:get "getDropDownBackground" "dropDownBackground")
  (:method "setDropDownAnchor" "(I)V" (id) (:public))
  (:method "getListSelection" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "popupShowing"))
                   (java-field "listSelection")
                   (dex-sget "~AdapterView;" "INVALID_POSITION" "I"))))
  (:method "setListSelection" "(I)V" (position) (:public)
    (when (and (dex-if-nez (java-field "popupShowing")) (dex-if-gez position))
      (java-set-field "listSelection" position)))
  (:method "clearListSelection" "()V" () (:public)
    (java-set-field "listSelection" (dex-sget "~AdapterView;" "INVALID_POSITION" "I")))
  (:method "performCompletion" "()V" () (:public)
    (when (or
            (or (dex-if-eqz (java-field "adapter")) (dex-if-ltz (java-field "listSelection")))
            (dex-if-ge (java-field "listSelection")
              (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getCount" "()I")))
      (java-return))
    (let ((item (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItem" "(I)~Object;"
                  (java-field "listSelection"))))
      (java-set-field "blockCompletion" 1)
      (java-self "replaceText" this (java-self "convertSelectionToString" this item))
      (java-set-field "blockCompletion" 0)
      (when (dex-if-nez (java-field "itemClickListener"))
        (dex-invoke-interface (java-field "itemClickListener") "~AdapterView$OnItemClickListener;"
          "onItemClick" "(~AdapterView;~View;IJ)V" 0 0 (java-field "listSelection")
          (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItemId" "(I)J"
            (java-field "listSelection"))))
      (java-self "dismissDropDown" this)))
  (:get "isPerformingCompletion" "blockCompletion")
  (:method "convertSelectionToString" "(~Object;)~CharSequence;" (selected-item) (:protected)
    (java-return (if (dex-if-nez (java-field "filter"))
                   (dex-invoke-virtual (java-field "filter") "~Filter;" "convertResultToString"
                     "(~Object;)~CharSequence;" selected-item)
                   (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;" selected-item))))
  (:method "replaceText" "(~CharSequence;)V" (text) (:protected)
    (java-self "clearComposingText" this)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" text)
    (let ((e (dex-invoke-virtual this :self "getText" "()~Editable;")))
      (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;I)V" e
        (dex-invoke-interface e "~Editable;" "length" "()I"))))
  (:method "clearComposingText" "()V" () (:public))
  (:method "setText" "(~CharSequence;Z)V" (text filter) (:public)
    (when (dex-if-nez filter)
      (progn (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" text) (java-return)))
    (java-set-field "blockCompletion" 1)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" text)
    (java-set-field "blockCompletion" 0))
  (:set "setValidator" "validator" validator)
  (:get "getValidator" "validator")
  (:method "performValidation" "()V" () (:public)
    (when (dex-if-eqz (java-field "validator")) (java-return))
    (let ((text (dex-invoke-virtual this :self "getText" "()~Editable;")))
      (when (and
              (not (dex-if-nez (dex-invoke-static "~TextUtils;" "isEmpty" "(~CharSequence;)Z" text)))
              (not (dex-if-nez (dex-invoke-interface (java-field "validator")
                                 "~AutoCompleteTextView$Validator;" "isValid" "(~CharSequence;)Z" text))))
        (dex-invoke-virtual this :self "setText" "(~CharSequence;)V"
          (dex-invoke-interface (java-field "validator") "~AutoCompleteTextView$Validator;" "fixText"
            "(~CharSequence;)~CharSequence;" text)))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~AutoCompleteTextView$Validator;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AutoCompleteTextView;")
  (:method "isValid" "(~CharSequence;)Z" (text) (:public :abstract))
  (:method "fixText" "(~CharSequence;)~CharSequence;" (invalid-text) (:public :abstract)))
(java-class "~AutoCompleteTextView$OnDismissListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AutoCompleteTextView;")
  (:method "onDismiss" "()V" () (:public :abstract)))
(java-class "~AutoCompleteTextView$1;"
  (:super "~Object;" :interfaces ("~TextWatcher;") :source t)
  (:field "this$0" "~AutoCompleteTextView;" (:final :synthetic))
  (:method "<init>" "(~AutoCompleteTextView;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "beforeTextChanged" "(~CharSequence;III)V" (s start count after) (:public))
  (:method "onTextChanged" "(~CharSequence;III)V" (s start before count) (:public))
  (:method "afterTextChanged" "(~Editable;)V" (s) (:public)
    (dex-invoke-direct (java-field "this$0") "~AutoCompleteTextView;" "doAfterTextChanged" "()V")))
(java-class "~BaseAdapter;"
  (:super "~Object;" :interfaces ("~ListAdapter;" "~SpinnerAdapter;") :access (:public :abstract) :source t)
  (:field "observers" "~ArrayList;" (:private :final))
  (:field "autofillOptions" "[~CharSequence;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "observers" (java-new "~ArrayList;" "()V")))
  (:method "hasStableIds" "()Z" () (:public) (java-return 0))
  (:method "registerDataSetObserver" "(~DataSetObserver;)V" (observer) (:public)
    (when (dex-if-eqz observer)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "The observer is null."))))
    (let ((%monitor-1 (java-field "observers")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (when (dex-if-nez (dex-invoke-virtual (java-field "observers") "~ArrayList;" "contains"
                              "(~Object;)Z" observer))
            (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                         (java-string "Observer " ("~Object;" observer) " is already registered."))))
          (dex-invoke-virtual (java-field "observers") "~ArrayList;" "add" "(~Object;)Z" observer))
        (dex-monitor-exit %monitor-1))))
  (:method "unregisterDataSetObserver" "(~DataSetObserver;)V" (observer) (:public)
    (when (dex-if-eqz observer)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "The observer is null."))))
    (let ((%monitor-1 (java-field "observers")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (when (not (dex-if-nez (dex-invoke-virtual (java-field "observers") "~ArrayList;" "remove"
                                 "(~Object;)Z" observer)))
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "Observer " ("~Object;" observer) " was not registered."))))
        (dex-monitor-exit %monitor-1))))
  (:method "observers" "()[~DataSetObserver;" () (:private)
    (let ((%monitor-1 (java-field "observers")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (java-return (dex-check-cast "[~DataSetObserver;"
                       (dex-invoke-virtual (java-field "observers") "~ArrayList;" "toArray"
                         "([~Object;)[~Object;" (dex-new-array "[~DataSetObserver;" 0))))
        (dex-monitor-exit %monitor-1))))
  (:method "notifyDataSetChanged" "()V" () (:public)
    (let ((o (java-self "observers" this)))
      (let* ((i (dex-sub-int (dex-array-length o) 1)))
        (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
          (dex-invoke-virtual (dex-aget-object o i) "~DataSetObserver;" "onChanged" "()V")))))
  (:method "notifyDataSetInvalidated" "()V" () (:public)
    (let ((o (java-self "observers" this)))
      (let* ((i (dex-sub-int (dex-array-length o) 1)))
        (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
          (dex-invoke-virtual (dex-aget-object o i) "~DataSetObserver;" "onInvalidated" "()V")))))
  (:method "areAllItemsEnabled" "()Z" () (:public) (java-return 1))
  (:method "isEnabled" "(I)Z" (position) (:public) (java-return 1))
  (:method "getDropDownView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public)
    (java-return (dex-invoke-virtual this :self "getView" "(I~View;~ViewGroup;)~View;" position convert-view
                   parent)))
  (:method "getItemViewType" "(I)I" (position) (:public) (java-return 0))
  (:method "getViewTypeCount" "()I" () (:public) (java-return 1))
  (:method "isEmpty" "()Z" () (:public)
    (java-return (b2i (dex-if-eqz (dex-invoke-virtual this :self "getCount" "()I")))))
  (:get "getAutofillOptions" "autofillOptions")
  (:set "setAutofillOptions" "autofillOptions" options (:public :varargs)))
(java-class "~Button;"
  (:super "~TextView;" :access (:public) :source t)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~TextView;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (dex-invoke-virtual this :self "setClickable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setGravity" "(I)V" (dex-sget "~Gravity;" "CENTER" "I")))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~CheckBox;"
  (:super "~CompoundButton;" :access (:public) :source t)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~Checkable;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "setChecked" "(Z)V" (checked) (:public :abstract))
  (:method "isChecked" "()Z" () (:public :abstract))
  (:method "toggle" "()V" () (:public :abstract)))
(java-class "Landroid/widget/CheckedTextView;"
  (:super "~TextView;" :interfaces ("~Checkable;") :access (:public) :source t)
  (:field "CHECKED_STATE_SET" "[I" (:private :static :final))
  (:field "checked" "Z" (:private))
  (:field "checkMark" "~Drawable;" (:private))
  (:field "checkMarkTint" "~ColorStateList;" (:private))
  (:field "checkMarkTintMode" "~PorterDuff$Mode;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:method "toggle" "()V" () (:public)
    (java-self "setChecked" this (b2i (not (dex-if-nez (java-field "checked"))))))
  (:get "isChecked" "checked")
  (:method "setChecked" "(Z)V" (checked) (:public)
    (when (dex-if-ne (java-field "checked") checked)
      (progn (java-set-field "checked" checked) (dex-invoke-virtual this :self "refreshDrawableState" "()V"))))
  (:method "setCheckMarkDrawable" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setCheckMarkDrawable" "(~Drawable;)V"
      (if (dex-if-nez res-id)
        (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;"
          "getDrawable" "(I)~Drawable;" res-id)
        0)))
  (:method "setCheckMarkDrawable" "(~Drawable;)V" (d) (:public)
    (when (dex-if-nez (java-field "checkMark"))
      (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "setCallback" "(~Drawable$Callback;)V" 0))
    (java-set-field "checkMark" d)
    (when (dex-if-nez d)
      (progn
        (dex-invoke-virtual d "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (when (dex-if-nez (dex-invoke-virtual d "~Drawable;" "isStateful" "()Z"))
          (dex-invoke-virtual d "~Drawable;" "setState" "([I)Z"
            (dex-invoke-virtual this :self "getDrawableState" "()[I")))
        (when (dex-if-nez (java-field "checkMarkTint"))
          (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V" (java-field "checkMarkTint")))
        (when (dex-if-nez (java-field "checkMarkTintMode"))
          (dex-invoke-virtual d "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V"
            (java-field "checkMarkTintMode")))
        (when (dex-if-gtz (dex-invoke-virtual d "~Drawable;" "getIntrinsicHeight" "()I"))
          (dex-invoke-virtual this :self "setMinimumHeight" "(I)V"
            (dex-invoke-virtual d "~Drawable;" "getIntrinsicHeight" "()I")))))
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getCheckMarkDrawable" "checkMark")
  (:method "setCheckMarkTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "checkMarkTint" tint)
    (when (dex-if-nez (java-field "checkMark"))
      (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:get "getCheckMarkTintList" "checkMarkTint")
  (:method "setCheckMarkTintMode" "(~PorterDuff$Mode;)V" (tint-mode) (:public)
    (java-set-field "checkMarkTintMode" tint-mode)
    (when (dex-if-nez (java-field "checkMark"))
      (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" tint-mode)))
  (:get "getCheckMarkTintMode" "checkMarkTintMode")
  (:method "getCompoundPaddingRight" "()I" () (:public)
    (let ((padding (dex-invoke-super this "~TextView;" "getCompoundPaddingRight" "()I")))
      (java-return (if (dex-if-nez (java-field "checkMark"))
                     (dex-add-int padding (dex-invoke-static "~Math;" "max" "(II)I" 0
                                            (dex-invoke-virtual (java-field "checkMark") "~Drawable;"
                                              "getIntrinsicWidth" "()I")))
                     padding))))
  (:method "onCreateDrawableState" "(I)[I" (extra-space) (:protected)
    (let ((state (dex-invoke-super this "~TextView;" "onCreateDrawableState" "(I)[I"
                   (dex-add-int extra-space 1))))
      (when (dex-if-nez (java-field "checked"))
        (dex-invoke-static "~View;" "mergeDrawableStates" "([I[I)[I" state (java-sget "CHECKED_STATE_SET")))
      (java-return state)))
  (:method "drawableStateChanged" "()V" () (:protected)
    (dex-invoke-super this "~TextView;" "drawableStateChanged" "()V")
    (when (and
            (and
              (dex-if-nez (java-field "checkMark"))
              (dex-if-nez (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "isStateful" "()Z")))
            (dex-if-nez (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "setState" "([I)Z"
                          (dex-invoke-virtual this :self "getDrawableState" "()[I"))))
      (dex-invoke-virtual this :self "invalidateDrawable" "(~Drawable;)V" (java-field "checkMark"))))
  (:method "verifyDrawable" "(~Drawable;)Z" (who) (:protected)
    (java-return (b2i (or
                        (dex-if-eq who (java-field "checkMark"))
                        (dex-if-nez (dex-invoke-super this "~TextView;" "verifyDrawable" "(~Drawable;)Z" who))))))
  (:method "jumpDrawablesToCurrentState" "()V" () (:public)
    (dex-invoke-super this "~TextView;" "jumpDrawablesToCurrentState" "()V")
    (when (dex-if-nez (java-field "checkMark"))
      (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "jumpToCurrentState" "()V")))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected)
    (dex-invoke-super this "~TextView;" "onDraw" "(~Canvas;)V" canvas)
    (when (dex-if-eqz (java-field "checkMark")) (java-return))
    (let ((w (dex-invoke-static "~Math;" "max" "(II)I" 0
               (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "getIntrinsicWidth" "()I"))))
      (let ((h (dex-invoke-static "~Math;" "max" "(II)I" 0
                 (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "getIntrinsicHeight" "()I"))))
        (let ((g (dex-and-int (dex-invoke-virtual this :self "getGravity" "()I")
                   (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I"))))
          (let ((top (if (dex-if-eq g (dex-sget "~Gravity;" "BOTTOM" "I"))
                       (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I") h)
                       (if (dex-if-eq g (dex-sget "~Gravity;" "CENTER_VERTICAL" "I"))
                         (dex-div-int (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I") h) 2)
                         0))))
            (let ((right (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
                           (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
              (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "setBounds" "(IIII)V"
                (dex-sub-int right w) top right (dex-add-int top h))
              (dex-invoke-virtual (java-field "checkMark") "~Drawable;" "draw" "(~Canvas;)V" canvas)))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CHECKED_STATE_SET" (java-array "[I" 16842912))))
(java-class "~CompoundButton;"
  (:super "~Button;" :interfaces ("~Checkable;") :access (:public :abstract) :source t)
  (:field "CHECKED_STATE_SET" "[I" (:private :static :final))
  (:fields "Z" (:private) "checked" "broadcasting")
  (:field "buttonDrawable" "~Drawable;" (:private))
  (:field "buttonTint" "~ColorStateList;" (:private))
  (:field "buttonTintMode" "~PorterDuff$Mode;" (:private))
  (:field "onCheckedChangeListener" "~CompoundButton$OnCheckedChangeListener;" (:private))
  (:field "widgetListener" "~CompoundButton$OnCheckedChangeListener;")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~Button;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (dex-invoke-virtual this :self "setGravity" "(I)V"
      (dex-or-int (dex-sget "~Gravity;" "CENTER_VERTICAL" "I") (dex-sget "~Gravity;" "START" "I"))))
  (:method "toggle" "()V" () (:public)
    (java-self "setChecked" this (b2i (not (dex-if-nez (java-field "checked"))))))
  (:method "performClick" "()Z" () (:public)
    (java-self "toggle" this)
    (let ((handled (dex-invoke-super this "~Button;" "performClick" "()Z")))
      (when (not (dex-if-nez handled))
        (dex-invoke-virtual this :self "playSoundEffect" "(I)V"
          (dex-sget "~SoundEffectConstants;" "CLICK" "I")))
      (java-return handled)))
  (:get "isChecked" "checked")
  (:method "setChecked" "(Z)V" (checked) (:public)
    (when (dex-if-eq (java-field "checked") checked) (java-return))
    (java-set-field "checked" checked)
    (dex-invoke-virtual this :self "refreshDrawableState" "()V")
    (when (dex-if-nez (java-field "broadcasting")) (java-return))
    (java-set-field "broadcasting" 1)
    (when (dex-if-nez (java-field "onCheckedChangeListener"))
      (dex-invoke-interface (java-field "onCheckedChangeListener") "~CompoundButton$OnCheckedChangeListener;"
        "onCheckedChanged" "(~CompoundButton;Z)V" this checked))
    (when (dex-if-nez (java-field "widgetListener"))
      (dex-invoke-interface (java-field "widgetListener") "~CompoundButton$OnCheckedChangeListener;"
        "onCheckedChanged" "(~CompoundButton;Z)V" this checked))
    (java-set-field "broadcasting" 0))
  (:set "setOnCheckedChangeListener" "onCheckedChangeListener" listener)
  (:method "setButtonDrawable" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setButtonDrawable" "(~Drawable;)V"
      (if (dex-if-nez res-id)
        (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;"
          "getDrawable" "(I)~Drawable;" res-id)
        0)))
  (:method "setButtonDrawable" "(~Drawable;)V" (drawable) (:public)
    (when (dex-if-eq (java-field "buttonDrawable") drawable) (java-return))
    (when (dex-if-nez (java-field "buttonDrawable"))
      (progn
        (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "setCallback" "(~Drawable$Callback;)V"
          0)
        (dex-invoke-virtual this :self "unscheduleDrawable" "(~Drawable;)V" (java-field "buttonDrawable"))))
    (java-set-field "buttonDrawable" drawable)
    (when (dex-if-nez drawable)
      (progn
        (dex-invoke-virtual drawable "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (when (dex-if-nez (dex-invoke-virtual drawable "~Drawable;" "isStateful" "()Z"))
          (dex-invoke-virtual drawable "~Drawable;" "setState" "([I)Z"
            (dex-invoke-virtual this :self "getDrawableState" "()[I")))
        (when (dex-if-nez (java-field "buttonTint"))
          (dex-invoke-virtual drawable "~Drawable;" "setTintList" "(~ColorStateList;)V"
            (java-field "buttonTint")))
        (when (dex-if-nez (java-field "buttonTintMode"))
          (dex-invoke-virtual drawable "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V"
            (java-field "buttonTintMode")))
        (java-self "buttonMinHeight" this
          (dex-invoke-virtual drawable "~Drawable;" "getIntrinsicHeight" "()I"))))
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "buttonMinHeight" "(I)V" (h) (:private)
    (when (dex-if-gtz h) (dex-invoke-virtual this :self "setMinimumHeight" "(I)V" h)))
  (:get "getButtonDrawable" "buttonDrawable")
  (:method "setButtonTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "buttonTint" tint)
    (when (dex-if-nez (java-field "buttonDrawable"))
      (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:get "getButtonTintList" "buttonTint")
  (:method "setButtonTintMode" "(~PorterDuff$Mode;)V" (tint-mode) (:public)
    (java-set-field "buttonTintMode" tint-mode)
    (when (dex-if-nez (java-field "buttonDrawable"))
      (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V"
        tint-mode)))
  (:get "getButtonTintMode" "buttonTintMode")
  (:method "getCompoundPaddingLeft" "()I" () (:public)
    (let ((padding (dex-invoke-super this "~Button;" "getCompoundPaddingLeft" "()I")))
      (java-return (if (dex-if-nez (java-field "buttonDrawable"))
                     (dex-add-int padding (dex-invoke-static "~Math;" "max" "(II)I" 0
                                            (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;"
                                              "getIntrinsicWidth" "()I")))
                     padding))))
  (:method "onCreateDrawableState" "(I)[I" (extra-space) (:protected)
    (let ((state (dex-invoke-super this "~Button;" "onCreateDrawableState" "(I)[I" (dex-add-int extra-space 1))))
      (when (dex-if-nez (java-field "checked"))
        (dex-invoke-static "~View;" "mergeDrawableStates" "([I[I)[I" state (java-sget "CHECKED_STATE_SET")))
      (java-return state)))
  (:method "drawableStateChanged" "()V" () (:protected)
    (dex-invoke-super this "~Button;" "drawableStateChanged" "()V")
    (when (and
            (and
              (dex-if-nez (java-field "buttonDrawable"))
              (dex-if-nez (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "isStateful" "()Z")))
            (dex-if-nez (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "setState" "([I)Z"
                          (dex-invoke-virtual this :self "getDrawableState" "()[I"))))
      (dex-invoke-virtual this :self "invalidateDrawable" "(~Drawable;)V" (java-field "buttonDrawable"))))
  (:method "drawableHotspotChanged" "(FF)V" (x y) (:public)
    (dex-invoke-super this "~Button;" "drawableHotspotChanged" "(FF)V" x y)
    (when (dex-if-nez (java-field "buttonDrawable"))
      (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "setHotspot" "(FF)V" x y)))
  (:method "verifyDrawable" "(~Drawable;)Z" (who) (:protected)
    (java-return (b2i (or
                        (dex-if-nez (dex-invoke-super this "~Button;" "verifyDrawable" "(~Drawable;)Z" who))
                        (dex-if-eq who (java-field "buttonDrawable"))))))
  (:method "jumpDrawablesToCurrentState" "()V" () (:public)
    (dex-invoke-super this "~Button;" "jumpDrawablesToCurrentState" "()V")
    (when (dex-if-nez (java-field "buttonDrawable"))
      (dex-invoke-virtual (java-field "buttonDrawable") "~Drawable;" "jumpToCurrentState" "()V")))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected)
    (let ((d (java-field "buttonDrawable")))
      (when (dex-if-nez d)
        (let ((h (dex-invoke-static "~Math;" "max" "(II)I" 0
                   (dex-invoke-virtual d "~Drawable;" "getIntrinsicHeight" "()I"))))
          (let ((w (dex-invoke-static "~Math;" "max" "(II)I" 0
                     (dex-invoke-virtual d "~Drawable;" "getIntrinsicWidth" "()I"))))
            (let ((g (dex-and-int (dex-invoke-virtual this :self "getGravity" "()I")
                       (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I"))))
              (let ((top (if (dex-if-eq g (dex-sget "~Gravity;" "BOTTOM" "I"))
                           (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I") h)
                           (if (dex-if-eq g (dex-sget "~Gravity;" "CENTER_VERTICAL" "I"))
                             (dex-div-int (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I") h) 2)
                             0))))
                (dex-invoke-virtual d "~Drawable;" "setBounds" "(IIII)V" 0 top w (dex-add-int top h))
                (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas))))))
      (dex-invoke-super this "~Button;" "onDraw" "(~Canvas;)V" canvas)))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CHECKED_STATE_SET" (java-array "[I" 16842912))))
(java-class "~CompoundButton$OnCheckedChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~CompoundButton;")
  (:method "onCheckedChanged" "(~CompoundButton;Z)V" (button-view is-checked) (:public :abstract)))
(java-class "~CursorAdapter;"
  (:super "~BaseAdapter;" :interfaces ("~Filterable;") :access (:public :abstract) :source t)
  (:consts ("FLAG_AUTO_REQUERY" 1) ("FLAG_REGISTER_CONTENT_OBSERVER" 2))
  (:fields "Z" (:protected) "mDataValid" "mAutoRequery")
  (:field "mCursor" "~Cursor;" (:protected))
  (:field "mContext" "~Context;" (:protected))
  (:field "mRowIDColumn" "I" (:protected))
  (:field "observe" "Z" (:private))
  (:field "filterQueryProvider" "~FilterQueryProvider;" (:private))
  (:field "filter" "~Filter;" (:private))
  (:field "changeObserver" "~ContentObserver;" (:private :final))
  (:field "dataSetObserver" "~DataSetObserver;" (:private :final))
  (:method "<init>" "(~Context;~Cursor;)V" (context c) (:public :constructor)
    (dex-invoke-direct this "~BaseAdapter;" "<init>" "()V")
    (java-set-field "changeObserver"
      (java-new "~CursorAdapter$1;" "(~CursorAdapter;~Handler;)V" this (java-new "~Handler;" "()V")))
    (java-set-field "dataSetObserver" (java-new "~CursorAdapter$2;" "(~CursorAdapter;)V" this))
    (dex-invoke-virtual this :self "init" "(~Context;~Cursor;I)V" context c (java-sget "FLAG_AUTO_REQUERY")))
  (:method "<init>" "(~Context;~Cursor;Z)V" (context c auto-requery) (:public :constructor)
    (dex-invoke-direct this "~BaseAdapter;" "<init>" "()V")
    (java-set-field "changeObserver"
      (java-new "~CursorAdapter$1;" "(~CursorAdapter;~Handler;)V" this (java-new "~Handler;" "()V")))
    (java-set-field "dataSetObserver" (java-new "~CursorAdapter$2;" "(~CursorAdapter;)V" this))
    (dex-invoke-virtual this :self "init" "(~Context;~Cursor;I)V" context c
      (if (dex-if-nez auto-requery)
        (java-sget "FLAG_AUTO_REQUERY")
        (java-sget "FLAG_REGISTER_CONTENT_OBSERVER"))))
  (:method "<init>" "(~Context;~Cursor;I)V" (context c flags) (:public :constructor)
    (dex-invoke-direct this "~BaseAdapter;" "<init>" "()V")
    (java-set-field "changeObserver"
      (java-new "~CursorAdapter$1;" "(~CursorAdapter;~Handler;)V" this (java-new "~Handler;" "()V")))
    (java-set-field "dataSetObserver" (java-new "~CursorAdapter$2;" "(~CursorAdapter;)V" this))
    (dex-invoke-virtual this :self "init" "(~Context;~Cursor;I)V" context c flags))
  (:method "init" "(~Context;~Cursor;Z)V" (context c auto-requery) (:protected)
    (dex-invoke-virtual this :self "init" "(~Context;~Cursor;I)V" context c
      (if (dex-if-nez auto-requery)
        (java-sget "FLAG_AUTO_REQUERY")
        (java-sget "FLAG_REGISTER_CONTENT_OBSERVER"))))
  (:method "init" "(~Context;~Cursor;I)V" (context c flags) ()
    (java-set-field "mAutoRequery" (b2i (dex-if-nez (dex-and-int flags (java-sget "FLAG_AUTO_REQUERY")))))
    (java-set-field "observe"
      (b2i (or
             (dex-if-nez (java-field "mAutoRequery"))
             (dex-if-nez (dex-and-int flags (java-sget "FLAG_REGISTER_CONTENT_OBSERVER"))))))
    (java-set-field "mContext" context)
    (java-set-field "mCursor" c)
    (java-set-field "mDataValid" (b2i (dex-if-nez c)))
    (java-set-field "mRowIDColumn"
      (if (dex-if-nez c)
        (dex-invoke-interface c "~Cursor;" "getColumnIndexOrThrow" "(~String;)I" (dex-const-string "_id"))
        -1))
    (when (dex-if-nez c) (java-self "register" this c)))
  (:method "register" "(~Cursor;)V" (c) (:private)
    (when (dex-if-nez (java-field "observe"))
      (dex-invoke-interface c "~Cursor;" "registerContentObserver" "(~ContentObserver;)V"
        (java-field "changeObserver")))
    (dex-invoke-interface c "~Cursor;" "registerDataSetObserver" "(~DataSetObserver;)V"
      (java-field "dataSetObserver")))
  (:method "unregister" "(~Cursor;)V" (c) (:private)
    (when (dex-if-nez (java-field "observe"))
      (dex-invoke-interface c "~Cursor;" "unregisterContentObserver" "(~ContentObserver;)V"
        (java-field "changeObserver")))
    (dex-invoke-interface c "~Cursor;" "unregisterDataSetObserver" "(~DataSetObserver;)V"
      (java-field "dataSetObserver")))
  (:get "getCursor" "mCursor")
  (:method "getCount" "()I" () (:public)
    (java-return (if (and (dex-if-nez (java-field "mDataValid")) (dex-if-nez (java-field "mCursor")))
                   (dex-invoke-interface (java-field "mCursor") "~Cursor;" "getCount" "()I")
                   0)))
  (:method "getItem" "(I)~Object;" (position) (:public)
    (when (or (not (dex-if-nez (java-field "mDataValid"))) (dex-if-eqz (java-field "mCursor")))
      (java-return 0))
    (dex-invoke-interface (java-field "mCursor") "~Cursor;" "moveToPosition" "(I)Z" position)
    (java-return (java-field "mCursor")))
  (:method "getItemId" "(I)J" (position) (:public)
    (java-return (if (and
                       (and (dex-if-nez (java-field "mDataValid")) (dex-if-nez (java-field "mCursor")))
                       (dex-if-nez (dex-invoke-interface (java-field "mCursor") "~Cursor;" "moveToPosition"
                                     "(I)Z" position)))
                   (dex-invoke-interface (java-field "mCursor") "~Cursor;" "getLong" "(I)J"
                     (java-field "mRowIDColumn"))
                   (dex-int-to-long 0))))
  (:method "hasStableIds" "()Z" () (:public) (java-return 1))
  (:method "getView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public)
    (when (not (dex-if-nez (java-field "mDataValid")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "this should only be called when the cursor is valid"))))
    (when (not (dex-if-nez (dex-invoke-interface (java-field "mCursor") "~Cursor;" "moveToPosition" "(I)Z"
                             position)))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "couldn't move cursor to position " ("I" position)))))
    (let ((v (if (dex-if-nez convert-view)
               convert-view
               (java-self "newView" this (java-field "mContext") (java-field "mCursor") parent))))
      (java-self "bindView" this v (java-field "mContext") (java-field "mCursor"))
      (java-return v)))
  (:method "getDropDownView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public)
    (when (not (dex-if-nez (java-field "mDataValid"))) (java-return 0))
    (dex-invoke-interface (java-field "mCursor") "~Cursor;" "moveToPosition" "(I)Z" position)
    (let ((v (if (dex-if-nez convert-view)
               convert-view
               (java-self "newDropDownView" this (java-field "mContext") (java-field "mCursor") parent))))
      (java-self "bindView" this v (java-field "mContext") (java-field "mCursor"))
      (java-return v)))
  (:method "newView" "(~Context;~Cursor;~ViewGroup;)~View;" (context cursor parent) (:public :abstract))
  (:method "newDropDownView" "(~Context;~Cursor;~ViewGroup;)~View;" (context cursor parent) (:public)
    (java-return (java-self "newView" this context cursor parent)))
  (:method "bindView" "(~View;~Context;~Cursor;)V" (view context cursor) (:public :abstract))
  (:method "changeCursor" "(~Cursor;)V" (cursor) (:public)
    (let ((old (java-self "swapCursor" this cursor)))
      (when (dex-if-nez old) (dex-invoke-interface old "~Cursor;" "close" "()V"))))
  (:method "swapCursor" "(~Cursor;)~Cursor;" (new-cursor) (:public)
    (when (dex-if-eq new-cursor (java-field "mCursor")) (java-return 0))
    (let ((old (java-field "mCursor")))
      (when (dex-if-nez old) (java-self "unregister" this old))
      (java-set-field "mCursor" new-cursor)
      (if (dex-if-nez new-cursor)
        (progn
          (java-self "register" this new-cursor)
          (java-set-field "mRowIDColumn"
            (dex-invoke-interface new-cursor "~Cursor;" "getColumnIndexOrThrow" "(~String;)I"
              (dex-const-string "_id")))
          (java-set-field "mDataValid" 1)
          (dex-invoke-virtual this :self "notifyDataSetChanged" "()V"))
        (progn
          (java-set-field "mRowIDColumn" -1)
          (java-set-field "mDataValid" 0)
          (dex-invoke-virtual this :self "notifyDataSetInvalidated" "()V")))
      (java-return old)))
  (:method "convertToString" "(~Cursor;)~CharSequence;" (cursor) (:public)
    (java-return (if (dex-if-eqz cursor)
                   (dex-const-string "")
                   (dex-invoke-interface cursor "~Cursor;" "toString" "()~String;"))))
  (:method "runQueryOnBackgroundThread" "(~CharSequence;)~Cursor;" (constraint) (:public)
    (java-return (if (dex-if-nez (java-field "filterQueryProvider"))
                   (dex-invoke-interface (java-field "filterQueryProvider") "~FilterQueryProvider;" "runQuery"
                     "(~CharSequence;)~Cursor;" constraint)
                   (java-field "mCursor"))))
  (:method "getFilter" "()~Filter;" () (:public)
    (when (dex-if-eqz (java-field "filter"))
      (java-set-field "filter" (java-new "~CursorAdapter$3;" "(~CursorAdapter;)V" this)))
    (java-return (java-field "filter")))
  (:get "getFilterQueryProvider" "filterQueryProvider")
  (:set "setFilterQueryProvider" "filterQueryProvider" filter-query-provider)
  (:method "onContentChanged" "()V" () (:protected)
    (when (and
            (and (dex-if-nez (java-field "mAutoRequery")) (dex-if-nez (java-field "mCursor")))
            (not (dex-if-nez (dex-invoke-interface (java-field "mCursor") "~Cursor;" "isClosed" "()Z"))))
      (java-set-field "mDataValid" (dex-invoke-interface (java-field "mCursor") "~Cursor;" "requery" "()Z")))))
(java-class "~CursorAdapter$1;"
  (:super "~ContentObserver;" :source t)
  (:field "this$0" "~CursorAdapter;" (:final :synthetic))
  (:method "<init>" "(~CursorAdapter;~Handler;)V" (%outer handler) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~ContentObserver;" "<init>" "(~Handler;)V" handler))
  (:method "deliverSelfNotifications" "()Z" () (:public) (java-return 1))
  (:method "onChange" "(Z)V" (self-change) (:public)
    (dex-invoke-virtual (java-field "this$0") "~CursorAdapter;" "onContentChanged" "()V")))
(java-class "~CursorAdapter$2;"
  (:super "~DataSetObserver;" :source t)
  (:field "this$0" "~CursorAdapter;" (:final :synthetic))
  (:method "<init>" "(~CursorAdapter;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~DataSetObserver;" "<init>" "()V"))
  (:method "onChanged" "()V" () (:public)
    (let* ((%object-1 (java-field "this$0")))
      (dex-iput-boolean %object-1 "~CursorAdapter;" "mDataValid" "Z" 1))
    (dex-invoke-virtual (java-field "this$0") "~CursorAdapter;" "notifyDataSetChanged" "()V"))
  (:method "onInvalidated" "()V" () (:public)
    (let* ((%object-1 (java-field "this$0")))
      (dex-iput-boolean %object-1 "~CursorAdapter;" "mDataValid" "Z" 0))
    (dex-invoke-virtual (java-field "this$0") "~CursorAdapter;" "notifyDataSetInvalidated" "()V")))
(java-class "~CursorAdapter$3;"
  (:super "~Filter;" :source t)
  (:field "this$0" "~CursorAdapter;" (:final :synthetic))
  (:method "<init>" "(~CursorAdapter;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Filter;" "<init>" "()V"))
  (:method "convertResultToString" "(~Object;)~CharSequence;" (result-value) (:public)
    (java-return (dex-invoke-virtual (java-field "this$0") "~CursorAdapter;" "convertToString"
                   "(~Cursor;)~CharSequence;" (dex-check-cast "~Cursor;" result-value))))
  (:method "performFiltering" "(~CharSequence;)~Filter$FilterResults;" (constraint) (:protected)
    (let ((c (dex-invoke-virtual (java-field "this$0") "~CursorAdapter;" "runQueryOnBackgroundThread"
               "(~CharSequence;)~Cursor;" constraint)))
      (let ((r (java-new "~Filter$FilterResults;" "()V")))
        (when (dex-if-nez c)
          (progn
            (dex-iput r "~Filter$FilterResults;" "count" "I"
              (dex-invoke-interface c "~Cursor;" "getCount" "()I"))
            (dex-iput-object r "~Filter$FilterResults;" "values" "~Object;" c)))
        (java-return r))))
  (:method "publishResults" "(~CharSequence;~Filter$FilterResults;)V" (constraint results) (:protected)
    (when (and
            (dex-if-nez (dex-iget-object results "~Filter$FilterResults;" "values" "~Object;"))
            (dex-if-ne (dex-iget-object results "~Filter$FilterResults;" "values" "~Object;")
              (dex-iget-object (java-field "this$0") "~CursorAdapter;" "mCursor" "~Cursor;")))
      (dex-invoke-virtual (java-field "this$0") "~CursorAdapter;" "changeCursor" "(~Cursor;)V"
        (dex-check-cast "~Cursor;" (dex-iget-object results "~Filter$FilterResults;" "values" "~Object;"))))))
(java-class "~DatePicker;"
  (:super "~FrameLayout;" :access (:public) :source t)
  (:fields "I" (:private) "year" "month" "day")
  (:fields "J" (:private) "minDate" "maxDate")
  (:field "firstDayOfWeek" "I" (:private))
  (:fields "Z" (:private) "calendarShown" "spinnersShown")
  (:field "listener" "~DatePicker$OnDateChangedListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "minDate" (dex-sget-wide "~Long;" "MIN_VALUE" "J"))
    (java-set-field "maxDate" (dex-sget-wide "~Long;" "MAX_VALUE" "J"))
    (java-set-field "firstDayOfWeek"
      (dex-invoke-virtual (dex-invoke-static "~Calendar;" "getInstance" "()~Calendar;") "~Calendar;"
        "getFirstDayOfWeek" "()I"))
    (java-set-field "calendarShown" 1)
    (java-set-field "spinnersShown" 1)
    (let ((c (dex-invoke-static "~Calendar;" "getInstance" "()~Calendar;")))
      (java-set-field "year" (dex-invoke-virtual c "~Calendar;" "get" "(I)I"
                               (dex-sget "~Calendar;" "YEAR" "I")))
      (java-set-field "month" (dex-invoke-virtual c "~Calendar;" "get" "(I)I"
                                (dex-sget "~Calendar;" "MONTH" "I")))
      (java-set-field "day" (dex-invoke-virtual c "~Calendar;" "get" "(I)I"
                              (dex-sget "~Calendar;" "DAY_OF_MONTH" "I")))))
  (:method "init" "(III~DatePicker$OnDateChangedListener;)V"
      (year month-of-year day-of-month on-date-changed-listener) (:public)
    (java-self "set" this year month-of-year day-of-month)
    (java-set-field "listener" on-date-changed-listener))
  (:set "setOnDateChangedListener" "listener" on-date-changed-listener)
  (:method "updateDate" "(III)V" (year month day-of-month) (:public)
    (when (and
            (dex-if-nez (java-self "set" this year month day-of-month))
            (dex-if-nez (java-field "listener")))
      (dex-invoke-interface (java-field "listener") "~DatePicker$OnDateChangedListener;" "onDateChanged"
        "(~DatePicker;III)V" this (java-field "year") (java-field "month") (java-field "day"))))
  (:method "set" "(III)Z" (y m d) (:private)
    (let ((c (dex-invoke-static "~Calendar;" "getInstance" "()~Calendar;")))
      (dex-invoke-virtual c "~Calendar;" "clear" "()V")
      (dex-invoke-virtual c "~Calendar;" "set" "(III)V" y m d)
      (let ((t% (dex-invoke-static "~Math;" "max" "(JJ)J" (java-field "minDate")
                  (dex-invoke-static "~Math;" "min" "(JJ)J" (java-field "maxDate")
                    (dex-invoke-virtual c "~Calendar;" "getTimeInMillis" "()J")))))
        (dex-invoke-virtual c "~Calendar;" "setTimeInMillis" "(J)V" t%)
        (let ((ny (dex-invoke-virtual c "~Calendar;" "get" "(I)I" (dex-sget "~Calendar;" "YEAR" "I"))))
          (let ((nm (dex-invoke-virtual c "~Calendar;" "get" "(I)I" (dex-sget "~Calendar;" "MONTH" "I"))))
            (let ((nd (dex-invoke-virtual c "~Calendar;" "get" "(I)I"
                        (dex-sget "~Calendar;" "DAY_OF_MONTH" "I"))))
              (when (and
                      (and (dex-if-eq ny (java-field "year")) (dex-if-eq nm (java-field "month")))
                      (dex-if-eq nd (java-field "day")))
                (java-return 0))
              (java-set-field "year" ny)
              (java-set-field "month" nm)
              (java-set-field "day" nd)
              (java-return 1)))))))
  (:get "getYear" "year")
  (:get "getMonth" "month")
  (:get "getDayOfMonth" "day")
  (:method "getMinDate" "()J" () (:public)
    (java-return (if (dex-if-eqz (dex-cmp-long (java-field "minDate") (dex-sget-wide "~Long;" "MIN_VALUE" "J")))
                   (dex-invoke-virtual (java-new "~GregorianCalendar;" "(III)V" 1900 0 1)
                     "~GregorianCalendar;" "getTimeInMillis" "()J")
                   (java-field "minDate"))))
  (:method "setMinDate" "(J)V" (min-date) (:public)
    (java-set-field "minDate" min-date)
    (java-self "set" this (java-field "year") (java-field "month") (java-field "day")))
  (:method "getMaxDate" "()J" () (:public)
    (java-return (if (dex-if-eqz (dex-cmp-long (java-field "maxDate") (dex-sget-wide "~Long;" "MAX_VALUE" "J")))
                   (dex-invoke-virtual (java-new "~GregorianCalendar;" "(III)V" 2100 11 31)
                     "~GregorianCalendar;" "getTimeInMillis" "()J")
                   (java-field "maxDate"))))
  (:method "setMaxDate" "(J)V" (max-date) (:public)
    (java-set-field "maxDate" max-date)
    (java-self "set" this (java-field "year") (java-field "month") (java-field "day")))
  (:method "setFirstDayOfWeek" "(I)V" (first-day-of-week) (:public)
    (when (or
            (dex-if-lt first-day-of-week (dex-sget "~Calendar;" "SUNDAY" "I"))
            (dex-if-gt first-day-of-week (dex-sget "~Calendar;" "SATURDAY" "I")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "firstDayOfWeek must be between 1 and 7"))))
    (java-set-field "firstDayOfWeek" first-day-of-week))
  (:get "getFirstDayOfWeek" "firstDayOfWeek")
  (:get "getCalendarViewShown" "calendarShown")
  (:set "setCalendarViewShown" "calendarShown" shown)
  (:get "getSpinnersShown" "spinnersShown")
  (:set "setSpinnersShown" "spinnersShown" shown)
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~DatePicker$OnDateChangedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~DatePicker;")
  (:method "onDateChanged" "(~DatePicker;III)V" (view year month-of-year day-of-month) (:public :abstract)))
(java-class "~EdgeEffect;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("TYPE_GLOW" 0) ("TYPE_STRETCH" 1))
  (:field "DEFAULT_BLEND_MODE" "~BlendMode;" (:public :static :final))
  (:fields "F" (:private) "distance" "velocity")
  (:fields "I" (:private) "width" "height" "color" "type")
  (:field "releaseTime" "J" (:private))
  (:field "blendMode" "~BlendMode;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "color" 872415231)
    (java-set-field "type" (java-sget "TYPE_STRETCH"))
    (java-set-field "releaseTime" (dex-int-to-long -1))
    (java-set-field "blendMode" (java-sget "DEFAULT_BLEND_MODE")))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "color" 872415231)
    (java-set-field "type" (java-sget "TYPE_STRETCH"))
    (java-set-field "releaseTime" (dex-int-to-long -1))
    (java-set-field "blendMode" (java-sget "DEFAULT_BLEND_MODE")))
  (:method "setSize" "(II)V" (width height) (:public)
    (java-set-field "width" width)
    (java-set-field "height" height))
  (:set "setType" "type" type)
  (:get "getType" "type")
  (:method "isFinished" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-eqz (dex-cmpl-float (java-field "distance") (dex-int-to-float 0)))
                        (dex-if-ltz (dex-cmp-long (java-field "releaseTime") (dex-int-to-long 0)))))))
  (:method "finish" "()V" () (:public)
    (java-set-field "distance" (dex-int-to-float 0))
    (java-set-field "releaseTime" (dex-int-to-long -1)))
  (:method "onPull" "(F)V" (delta-distance) (:public)
    (java-self "onPullDistance" this delta-distance (dex-const-float #x3F000000)))
  (:method "onPull" "(FF)V" (delta-distance displacement) (:public)
    (java-self "onPullDistance" this delta-distance displacement))
  (:method "onPullDistance" "(FF)F" (delta-distance displacement) (:public)
    (let ((before (java-field "distance")))
      (java-set-field "distance"
        (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 1)
            (dex-add-float (java-field "distance") delta-distance))))
      (java-set-field "releaseTime" (dex-int-to-long -1))
      (java-return (dex-sub-float (java-field "distance") before))))
  (:method "getDistance" "()F" () (:public)
    (when (dex-if-gez (dex-cmp-long (java-field "releaseTime") (dex-int-to-long 0)))
      (let ((t% (dex-div-float
                  (dex-long-to-float (dex-sub-long
                                       (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis"
                                         "()J") (java-field "releaseTime"))) (dex-const-float #x43960000))))
        (if (dex-if-gez (dex-cmpl-float t% (dex-int-to-float 1)))
          (progn
            (java-set-field "distance" (dex-int-to-float 0))
            (java-set-field "releaseTime" (dex-int-to-long -1)))
          (java-return (dex-mul-float
                         (dex-mul-float (java-field "distance") (dex-sub-float (dex-int-to-float 1) t%))
                         (dex-sub-float (dex-int-to-float 1) t%))))))
    (java-return (java-field "distance")))
  (:method "onRelease" "()V" () (:public)
    (when (and
            (dex-if-gtz (dex-cmpl-float (java-field "distance") (dex-int-to-float 0)))
            (dex-if-ltz (dex-cmp-long (java-field "releaseTime") (dex-int-to-long 0))))
      (java-set-field "releaseTime" (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J"))))
  (:method "onAbsorb" "(I)V" (velocity) (:public) (java-set-field "velocity" (dex-int-to-float velocity)))
  (:set "setColor" "color" color)
  (:get "getColor" "color")
  (:set "setBlendMode" "blendMode" blendmode)
  (:get "getBlendMode" "blendMode")
  (:get "getMaxHeight" "height")
  (:method "draw" "(~Canvas;)Z" (canvas) (:public)
    (let ((animating (b2i (dex-if-gez (dex-cmp-long (java-field "releaseTime") (dex-int-to-long 0))))))
      (java-self "getDistance" this)
      (java-return animating)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "DEFAULT_BLEND_MODE" (dex-sget-object "~BlendMode;" "SRC_ATOP" "~BlendMode;"))))
(java-class "~EditText;"
  (:super "~TextView;" :access (:public) :source t)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~TextView;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setFocusableInTouchMode" "(Z)V" 1)
    (dex-invoke-virtual this :self "setClickable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setLongClickable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setRawInputType" "(I)V" (dex-sget "~InputType;" "TYPE_CLASS_TEXT" "I"))
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" (dex-const-string "")))
  (:method "getFreezesText" "()Z" () (:public) (java-return 1))
  (:method "getDefaultEditable" "()Z" () (:protected) (java-return 1))
  (:method "getText" "()~Editable;" () (:public)
    :form
    (let ((e 0))
      (block method
        (let ((text (dex-invoke-super this "~TextView;" "getText" "()~CharSequence;")))
          (when (java-instance e "~Editable;" text) (java-return e))
          (dex-invoke-super this "~TextView;" "setText" "(~CharSequence;~TextView$BufferType;)V" text
            (dex-sget-object "~TextView$BufferType;" "EDITABLE" "~TextView$BufferType;"))
          (java-return (dex-check-cast "~Editable;"
                         (dex-invoke-super this "~TextView;" "getText" "()~CharSequence;")))))))
  (:method "setText" "(~CharSequence;~TextView$BufferType;)V" (text type) (:public)
    (dex-invoke-super this "~TextView;" "setText" "(~CharSequence;~TextView$BufferType;)V" text
      (dex-sget-object "~TextView$BufferType;" "EDITABLE" "~TextView$BufferType;")))
  (:method "setSelection" "(II)V" (start stop) (:public)
    (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;II)V" (java-self "getText" this) start stop))
  (:method "setSelection" "(I)V" (index) (:public)
    (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;I)V" (java-self "getText" this) index))
  (:method "selectAll" "()V" () (:public)
    (let ((e (java-self "getText" this)))
      (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;II)V" e 0
        (dex-invoke-interface e "~Editable;" "length" "()I"))))
  (:method "extendSelection" "(I)V" (index) (:public)
    (let ((e (java-self "getText" this)))
      (let ((start (dex-invoke-static "~Selection;" "getSelectionStart" "(~CharSequence;)I" e)))
        (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;II)V" e
          (if (dex-if-ltz start) index start) index))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "getText" "()~CharSequence;" "()~Editable;"))
(java-class "Landroid/widget/ExpandableListView;"
  (:super "~ListView;" :access (:public) :source t)
  (:consts ("PACKED_POSITION_TYPE_GROUP" 0) ("PACKED_POSITION_TYPE_CHILD" 1) ("PACKED_POSITION_TYPE_NULL" 2))
  (:field "PACKED_POSITION_VALUE_NULL" "J" (:public :static :final) 4294967295)
  (:const "CHILD_INDICATOR_INHERIT" -1)
  (:field "TYPE_MASK" "J" (:private :static :final) -9223372036854775808)
  (:field "GROUP_MASK" "J" (:private :static :final) 9223372032559808512)
  (:field "CHILD_MASK" "J" (:private :static :final) 4294967295)
  (:super-init "(~Context;)V" (context))
  (:super-init "(~Context;~AttributeSet;)V" (context attrs))
  (:super-init "(~Context;~AttributeSet;I)V" (context attrs def-style-attr))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:method "getPackedPositionType" "(J)I" (packed-position) (:public :static)
    (when (dex-if-eqz (dex-cmp-long packed-position (java-sget "PACKED_POSITION_VALUE_NULL")))
      (java-return (java-sget "PACKED_POSITION_TYPE_NULL")))
    (java-return (if (dex-if-nez (dex-cmp-long (dex-and-long packed-position (java-sget "TYPE_MASK"))
                                   (dex-int-to-long 0)))
                   (java-sget "PACKED_POSITION_TYPE_CHILD")
                   (java-sget "PACKED_POSITION_TYPE_GROUP"))))
  (:method "getPackedPositionGroup" "(J)I" (packed-position) (:public :static)
    (when (dex-if-eqz (dex-cmp-long packed-position (java-sget "PACKED_POSITION_VALUE_NULL")))
      (java-return -1))
    (java-return (dex-long-to-int (dex-ushr-long (dex-and-long packed-position (java-sget "GROUP_MASK")) 32))))
  (:method "getPackedPositionChild" "(J)I" (packed-position) (:public :static)
    (when (or
            (dex-if-eqz (dex-cmp-long packed-position (java-sget "PACKED_POSITION_VALUE_NULL")))
            (dex-if-eqz (dex-cmp-long (dex-and-long packed-position (java-sget "TYPE_MASK"))
                          (dex-int-to-long 0))))
      (java-return -1))
    (java-return (dex-long-to-int (dex-and-long packed-position (java-sget "CHILD_MASK")))))
  (:method "getPackedPositionForChild" "(II)J" (group-position child-position) (:public :static)
    (java-return (dex-or-long
                   (dex-or-long (java-sget "TYPE_MASK")
                     (dex-shl-long (dex-and-long (dex-int-to-long group-position) 2147483647) 32))
                   (dex-and-long (dex-int-to-long child-position) (java-sget "CHILD_MASK")))))
  (:method "getPackedPositionForGroup" "(I)J" (group-position) (:public :static)
    (java-return (dex-shl-long (dex-and-long (dex-int-to-long group-position) 2147483647) 32)))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~Filter;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "lock" "~Object;" (:private :final))
  (:field "generation" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "lock" (java-new "~Object;" "()V")))
  (:method "filter" "(~CharSequence;)V" (constraint) (:public :final)
    (dex-invoke-virtual this :self "filter" "(~CharSequence;~Filter$FilterListener;)V" constraint 0))
  (:method "filter" "(~CharSequence;~Filter$FilterListener;)V" (constraint listener) (:public :final)
    (let ((looper (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (let ((handler (java-new "~Handler;" "(~Looper;)V"
                       (if (dex-if-nez looper)
                         looper
                         (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))))
        (let ((id 0))
          (let ((%monitor-1 (java-field "lock")))
            (dex-monitor-enter %monitor-1)
            (unwind-protect
              (setq id (let* ((%old-2 (java-field "generation")) (%new-3 (dex-add-int %old-2 1)))
                         (java-set-field "generation" %new-3)
                         %new-3))
              (dex-monitor-exit %monitor-1)))
          (let ((t% (java-new "~Thread;" "(~Runnable;~String;)V"
                      (dex-invoke-custom "~Runnable;" "run" "()V"
                        (:invoke-direct :self "lambda$filter$0"
                          "(~CharSequence;~Handler;I~Filter$FilterListener;)V") this constraint handler id
                        listener) (dex-const-string "Filter"))))
            (dex-invoke-virtual t% "~Thread;" "setDaemon" "(Z)V" 1)
            (dex-invoke-virtual t% "~Thread;" "start" "()V"))))))
  (:method "performFiltering" "(~CharSequence;)~Filter$FilterResults;" (constraint) (:protected :abstract))
  (:method "publishResults" "(~CharSequence;~Filter$FilterResults;)V" (constraint results)
      (:protected :abstract))
  (:method "convertResultToString" "(~Object;)~CharSequence;" (result-value) (:public)
    (java-return (if (dex-if-eqz result-value)
                   (dex-const-string "")
                   (dex-invoke-virtual result-value "~Object;" "toString" "()~String;"))))
  (:method "lambda$static$1" "(I~CharSequence;~Filter$FilterResults;~Filter$FilterListener;)V"
      (id constraint r listener) (:private :synthetic)
    (let ((%monitor-1 (java-field "lock")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (when (dex-if-ne id (java-field "generation")) (java-return))
        (dex-monitor-exit %monitor-1)))
    (java-self "publishResults" this constraint r)
    (when (dex-if-nez listener)
      (dex-invoke-interface listener "~Filter$FilterListener;" "onFilterComplete" "(I)V"
        (if (dex-if-nez r) (dex-iget r "~Filter$FilterResults;" "count" "I") -1))))
  (:method "lambda$filter$0" "(~CharSequence;~Handler;I~Filter$FilterListener;)V"
      (constraint handler id listener) (:private :synthetic)
    (let ((results 0))
      (dex-try
        (setq results (java-self "performFiltering" this constraint))
        (:catch ("~RuntimeException;") e
          (dex-invoke-static "~Log;" "w" "(~String;~String;~Throwable;)I" (dex-const-string "Filter")
            (dex-const-string "An exception occurred during performFiltering()!") e)
          (setq results 0)))
      (let ((r results))
        (dex-invoke-virtual handler "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-direct :self "lambda$static$1"
              "(I~CharSequence;~Filter$FilterResults;~Filter$FilterListener;)V") this id constraint r listener))))))
(java-class "~Filter$FilterResults;"
  (:super "~Object;" :access (:public :static) :source t :outer "~Filter;")
  (:field "values" "~Object;" (:public))
  (:field "count" "I" (:public))
  (:super-init "()V" ()))
(java-class "~Filter$FilterListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Filter;")
  (:method "onFilterComplete" "(I)V" (count) (:public :abstract)))
(java-class "~FilterQueryProvider;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "runQuery" "(~CharSequence;)~Cursor;" (constraint) (:public :abstract)))
(java-class "~Filterable;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "getFilter" "()~Filter;" () (:public :abstract)))
(java-class "~FrameLayout;"
  (:super "~ViewGroup;" :access (:public) :source t)
  (:field "measureAllChildren" "Z" (:private))
  (:super-init "(~Context;)V" (context))
  (:super-init "(~Context;~AttributeSet;)V" (context attrs))
  (:super-init "(~Context;~AttributeSet;I)V" (context attrs def-style-attr))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:set "setMeasureAllChildren" "measureAllChildren" measure-all)
  (:get "getMeasureAllChildren" "measureAllChildren")
  (:method "setForegroundGravity" "(I)V" (foreground-gravity) (:public))
  (:method "generateDefaultLayoutParams" "()~FrameLayout$LayoutParams;" () (:protected)
    (java-return (java-new "~FrameLayout$LayoutParams;" "(II)V"
                   (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")
                   (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))))
  (:method "checkLayoutParams" "(~ViewGroup$LayoutParams;)Z" (p) (:protected)
    (java-return (b2i (dex-if-nez (dex-instance-of p "~FrameLayout$LayoutParams;")))))
  (:method "generateLayoutParams" "(~ViewGroup$LayoutParams;)~ViewGroup$LayoutParams;" (lp) (:protected)
    :form
    (let ((l 0) (m 0))
      (block method
        (when (java-instance l "~FrameLayout$LayoutParams;" lp)
          (java-return (java-new "~FrameLayout$LayoutParams;" "(~FrameLayout$LayoutParams;)V" l)))
        (when (java-instance m "~ViewGroup$MarginLayoutParams;" lp)
          (java-return (java-new "~FrameLayout$LayoutParams;" "(~ViewGroup$MarginLayoutParams;)V" m)))
        (java-return (java-new "~FrameLayout$LayoutParams;" "(~ViewGroup$LayoutParams;)V" lp)))))
  (:method "generateLayoutParams" "(~AttributeSet;)~FrameLayout$LayoutParams;" (attrs) (:public)
    (java-return (java-new "~FrameLayout$LayoutParams;" "(~Context;~AttributeSet;)V"
                   (dex-invoke-virtual this :self "getContext" "()~Context;") attrs)))
  (:method "shouldDelayChildPressedState" "()Z" () (:public) (java-return 0))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((count (dex-invoke-virtual this :self "getChildCount" "()I")))
      (let ((max-width 0))
        (let ((max-height 0))
          (let ((state 0))
            (let* ((i 0))
              (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
                (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
                  (when (and
                          (not (dex-if-nez (java-field "measureAllChildren")))
                          (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                            (dex-sget "~View;" "GONE" "I")))
                    (return-from continue))
                  (dex-invoke-virtual this :self "measureChildWithMargins" "(~View;IIII)V" c
                    width-measure-spec 0 height-measure-spec 0)
                  (let ((lp (dex-check-cast "~FrameLayout$LayoutParams;"
                              (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
                    (setq max-width (dex-invoke-static "~Math;" "max" "(II)I" max-width
                                      (dex-add-int
                                        (dex-add-int (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")
                                          (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))))
                    (setq max-height (dex-invoke-static "~Math;" "max" "(II)I" max-height
                                       (dex-add-int
                                         (dex-add-int
                                           (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")
                                           (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                                         (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))))
                    (setq state (dex-invoke-static "~View;" "combineMeasuredStates" "(II)I" state
                                  (dex-invoke-virtual c "~View;" "getMeasuredState" "()I")))))))
            (setq max-width (dex-add-int max-width (dex-add-int
                                                     (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                                                     (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
            (setq max-height (dex-add-int max-height (dex-add-int
                                                       (dex-invoke-virtual this :self "getPaddingTop" "()I")
                                                       (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
            (setq max-width (dex-invoke-static "~Math;" "max" "(II)I" max-width
                              (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")))
            (setq max-height (dex-invoke-static "~Math;" "max" "(II)I" max-height
                               (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
            (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
              (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" max-width width-measure-spec state)
              (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" max-height height-measure-spec
                (dex-shl-int state (dex-sget "~View;" "MEASURED_HEIGHT_STATE_SHIFT" "I"))))
            (let* ((i-2 0))
              (java-loop ((dex-if-lt i-2 count) (setq i-2 (dex-add-int i-2 1)))
                (let ((c-2 (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i-2)))
                  (when (dex-if-eq (dex-invoke-virtual c-2 "~View;" "getVisibility" "()I")
                          (dex-sget "~View;" "GONE" "I"))
                    (return-from continue))
                  (let ((lp-2 (dex-check-cast "~FrameLayout$LayoutParams;"
                                (dex-invoke-virtual c-2 "~View;" "getLayoutParams"
                                  "()~ViewGroup$LayoutParams;"))))
                    (when (and
                            (dex-if-ne (dex-iget lp-2 "~ViewGroup$LayoutParams;" "width" "I")
                              (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))
                            (dex-if-ne (dex-iget lp-2 "~ViewGroup$LayoutParams;" "height" "I")
                              (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")))
                      (return-from continue))
                    (let ((w (if (dex-if-eq (dex-iget lp-2 "~ViewGroup$LayoutParams;" "width" "I")
                                   (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))
                               (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                                 (dex-invoke-static "~Math;" "max" "(II)I" 0
                                   (dex-sub-int
                                     (dex-sub-int
                                       (dex-sub-int
                                         (dex-sub-int (dex-invoke-virtual this :self "getMeasuredWidth" "()I")
                                           (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                                         (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                                       (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                                     (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "rightMargin" "I")))
                                 (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                               (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I"
                                 width-measure-spec
                                 (dex-add-int
                                   (dex-add-int
                                     (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                                       (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                                     (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                                   (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                                 (dex-iget lp-2 "~ViewGroup$LayoutParams;" "width" "I")))))
                      (let ((h (if (dex-if-eq (dex-iget lp-2 "~ViewGroup$LayoutParams;" "height" "I")
                                     (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))
                                 (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                                   (dex-invoke-static "~Math;" "max" "(II)I" 0
                                     (dex-sub-int
                                       (dex-sub-int
                                         (dex-sub-int
                                           (dex-sub-int
                                             (dex-invoke-virtual this :self "getMeasuredHeight" "()I")
                                             (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                                           (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                                         (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                                       (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I")))
                                   (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                                 (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I"
                                   height-measure-spec
                                   (dex-add-int
                                     (dex-add-int
                                       (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                                         (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                                       (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                                     (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                                   (dex-iget lp-2 "~ViewGroup$LayoutParams;" "height" "I")))))
                        (dex-invoke-virtual c-2 "~View;" "measure" "(II)V" w h))))))))))))
  (:method "onLayout" "(ZIIII)V" (changed left top right bottom) (:protected)
    (let ((parent-left (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
      (let ((parent-right (dex-sub-int (dex-sub-int right left)
                            (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
        (let ((parent-top (dex-invoke-virtual this :self "getPaddingTop" "()I")))
          (let ((parent-bottom (dex-sub-int (dex-sub-int bottom top)
                                 (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
            (let* ((i 0))
              (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                          (setq i (dex-add-int i 1)))
                (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
                  (when (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                          (dex-sget "~View;" "GONE" "I"))
                    (return-from continue))
                  (let ((lp (dex-check-cast "~FrameLayout$LayoutParams;"
                              (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
                    (let ((w (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")))
                      (let ((h (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")))
                        (let ((gravity (if (dex-if-eq (dex-iget lp "~FrameLayout$LayoutParams;" "gravity" "I")
                                             -1)
                                         (dex-or-int (dex-sget "~Gravity;" "TOP" "I")
                                           (dex-sget "~Gravity;" "START" "I"))
                                         (dex-iget lp "~FrameLayout$LayoutParams;" "gravity" "I"))))
                          (let ((g (dex-invoke-static "~Gravity;" "getAbsoluteGravity" "(II)I" gravity
                                     (dex-invoke-virtual this :self "getLayoutDirection" "()I"))))
                            (let ((x 0))
                              (let ((y 0))
                                (block break-3
                                  (let ((%switch-4 (dex-and-int g (dex-sget "~Gravity;"
                                                                    "HORIZONTAL_GRAVITY_MASK" "I"))))
                                    (tagbody
                                      (dex-sparse-switch %switch-4 ((1) case-5) ((5) case-6) (:default case-7))
                                      case-5
                                      (setq x (dex-sub-int
                                                (dex-add-int
                                                  (dex-add-int parent-left (dex-div-int
                                                                             (dex-sub-int
                                                                               (dex-sub-int parent-right
                                                                                 parent-left) w) 2))
                                                  (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin"
                                                    "I")) (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                            "rightMargin" "I")))
                                      (return-from break-3)
                                      case-6
                                      (setq x (dex-sub-int (dex-sub-int parent-right w)
                                                (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin"
                                                  "I")))
                                      (return-from break-3)
                                      case-7
                                      (setq x (dex-add-int parent-left (dex-iget lp
                                                                         "~ViewGroup$MarginLayoutParams;"
                                                                         "leftMargin" "I")))
                                      (return-from break-3))))
                                (block break-8
                                  (let ((%switch-9 (dex-and-int gravity (dex-sget "~Gravity;"
                                                                          "VERTICAL_GRAVITY_MASK" "I"))))
                                    (tagbody
                                      (dex-sparse-switch %switch-9 ((16) case-10) ((80) case-11)
                                        (:default case-12))
                                      case-10
                                      (setq y (dex-sub-int
                                                (dex-add-int
                                                  (dex-add-int parent-top (dex-div-int
                                                                            (dex-sub-int
                                                                              (dex-sub-int parent-bottom
                                                                                parent-top) h) 2))
                                                  (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin"
                                                    "I")) (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                            "bottomMargin" "I")))
                                      (return-from break-8)
                                      case-11
                                      (setq y (dex-sub-int (dex-sub-int parent-bottom h)
                                                (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin"
                                                  "I")))
                                      (return-from break-8)
                                      case-12
                                      (setq y (dex-add-int parent-top (dex-iget lp
                                                                        "~ViewGroup$MarginLayoutParams;"
                                                                        "topMargin" "I")))
                                      (return-from break-8))))
                                (dex-invoke-virtual c "~View;" "layout" "(IIII)V" x y (dex-add-int x w)
                                  (dex-add-int y h)))))))))))))))))
  (:method "computeHorizontalScrollRange" "()I" () (:protected)
    (java-return (dex-invoke-virtual this :self "getWidth" "()I")))
  (:method "computeHorizontalScrollOffset" "()I" () (:protected)
    (java-return (dex-invoke-virtual this :self "getScrollX" "()I")))
  (:method "computeHorizontalScrollExtent" "()I" () (:protected)
    (java-return (dex-invoke-virtual this :self "getWidth" "()I")))
  (:method "computeVerticalScrollRange" "()I" () (:protected)
    (java-return (dex-invoke-virtual this :self "getHeight" "()I")))
  (:method "computeVerticalScrollOffset" "()I" () (:protected)
    (java-return (dex-invoke-virtual this :self "getScrollY" "()I")))
  (:method "computeVerticalScrollExtent" "()I" () (:protected)
    (java-return (dex-invoke-virtual this :self "getHeight" "()I")))
  (:method "onFinishInflate" "()V" () (:protected))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "generateDefaultLayoutParams" "()~ViewGroup$LayoutParams;" "()~FrameLayout$LayoutParams;"
    (:protected :bridge :synthetic))
  (:bridge "generateLayoutParams" "(~AttributeSet;)~ViewGroup$LayoutParams;"
    "(~AttributeSet;)~FrameLayout$LayoutParams;"))
(java-class "~FrameLayout$LayoutParams;"
  (:super "~ViewGroup$MarginLayoutParams;" :access (:public :static) :source t :outer "~FrameLayout;")
  (:const "UNSPECIFIED_GRAVITY" -1)
  (:field "gravity" "I" (:public))
  (:method "<init>" "(~Context;~AttributeSet;)V" (c attrs) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~Context;~AttributeSet;)V" c attrs)
    (java-set-field "gravity" (java-sget "UNSPECIFIED_GRAVITY")))
  (:method "<init>" "(II)V" (width height) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(II)V" width height)
    (java-set-field "gravity" (java-sget "UNSPECIFIED_GRAVITY")))
  (:method "<init>" "(III)V" (width height gravity) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(II)V" width height)
    (java-set-field "gravity" (java-sget "UNSPECIFIED_GRAVITY"))
    (java-set-field "gravity" gravity))
  (:method "<init>" "(~ViewGroup$LayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$LayoutParams;)V" source)
    (java-set-field "gravity" (java-sget "UNSPECIFIED_GRAVITY")))
  (:method "<init>" "(~ViewGroup$MarginLayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$MarginLayoutParams;)V"
      source)
    (java-set-field "gravity" (java-sget "UNSPECIFIED_GRAVITY")))
  (:method "<init>" "(~FrameLayout$LayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$MarginLayoutParams;)V"
      source)
    (java-set-field "gravity" (java-sget "UNSPECIFIED_GRAVITY"))
    (java-set-field "gravity" (dex-iget source :self "gravity" "I"))))
(java-class "~HeaderViewListAdapter;"
  (:super "~Object;" :interfaces ("~WrapperListAdapter;" "~Filterable;") :access (:public) :source t)
  (:field "adapter" "~ListAdapter;" (:private :final))
  (:fields "~ArrayList;" (:private :final) "headers" "footers")
  (:field "isFilterable" "Z" (:private :final))
  (:method "<init>" "(~ArrayList;~ArrayList;~ListAdapter;)V" (header-view-infos footer-view-infos adapter)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "adapter" adapter)
    (java-set-field "isFilterable" (b2i (dex-if-nez (dex-instance-of adapter "~Filterable;"))))
    (java-set-field "headers"
      (if (dex-if-nez header-view-infos) header-view-infos (java-new "~ArrayList;" "()V")))
    (java-set-field "footers"
      (if (dex-if-nez footer-view-infos) footer-view-infos (java-new "~ArrayList;" "()V"))))
  (:method "getHeadersCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I")))
  (:method "getFootersCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "footers") "~ArrayList;" "size" "()I")))
  (:method "inner" "()I" () (:private)
    (java-return (if (dex-if-nez (java-field "adapter"))
                   (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getCount" "()I")
                   0)))
  (:method "isEmpty" "()Z" () (:public)
    (java-return (b2i (or
                        (dex-if-eqz (java-field "adapter"))
                        (dex-if-nez (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "isEmpty"
                                      "()Z"))))))
  (:method "removeHeader" "(~View;)Z" (v) (:public)
    (java-return (dex-invoke-virtual (java-field "headers") "~ArrayList;" "removeIf" "(~Predicate;)Z"
                   (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
                     (:invoke-static :self "lambda$removeHeader$0" "(~View;~ListView$FixedViewInfo;)Z") v))))
  (:method "removeFooter" "(~View;)Z" (v) (:public)
    (java-return (dex-invoke-virtual (java-field "footers") "~ArrayList;" "removeIf" "(~Predicate;)Z"
                   (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
                     (:invoke-static :self "lambda$removeFooter$1" "(~View;~ListView$FixedViewInfo;)Z") v))))
  (:method "getCount" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-add-int (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I")
                     (java-self "inner" this))
                   (dex-invoke-virtual (java-field "footers") "~ArrayList;" "size" "()I"))))
  (:method "areAllItemsEnabled" "()Z" () (:public)
    (java-for-each (i "~ArrayList;" (java-field "headers") :as "~ListView$FixedViewInfo;"
                     :by dex-invoke-virtual)
      (when (not (dex-if-nez (dex-iget-boolean i "~ListView$FixedViewInfo;" "isSelectable" "Z")))
        (java-return 0)))
    (java-for-each (i-2 "~ArrayList;" (java-field "footers") :as "~ListView$FixedViewInfo;"
                     :by dex-invoke-virtual)
      (when (not (dex-if-nez (dex-iget-boolean i-2 "~ListView$FixedViewInfo;" "isSelectable" "Z")))
        (java-return 0)))
    (java-return (b2i (or
                        (dex-if-eqz (java-field "adapter"))
                        (dex-if-nez (dex-invoke-interface (java-field "adapter") "~ListAdapter;"
                                      "areAllItemsEnabled" "()Z"))))))
  (:method "isEnabled" "(I)Z" (position) (:public)
    (let ((h (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I")))
      (when (dex-if-lt position h)
        (java-return (dex-iget-boolean
                       (dex-check-cast "~ListView$FixedViewInfo;"
                         (dex-invoke-virtual (java-field "headers") "~ArrayList;" "get" "(I)~Object;" position))
                       "~ListView$FixedViewInfo;" "isSelectable" "Z")))
      (let ((p (dex-sub-int position h)))
        (when (dex-if-lt p (java-self "inner" this))
          (java-return (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "isEnabled" "(I)Z" p)))
        (java-return (dex-iget-boolean
                       (dex-check-cast "~ListView$FixedViewInfo;"
                         (dex-invoke-virtual (java-field "footers") "~ArrayList;" "get" "(I)~Object;"
                           (dex-sub-int p (java-self "inner" this)))) "~ListView$FixedViewInfo;"
                       "isSelectable" "Z")))))
  (:method "getItem" "(I)~Object;" (position) (:public)
    (let ((h (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I")))
      (when (dex-if-lt position h)
        (java-return (dex-iget-object
                       (dex-check-cast "~ListView$FixedViewInfo;"
                         (dex-invoke-virtual (java-field "headers") "~ArrayList;" "get" "(I)~Object;" position))
                       "~ListView$FixedViewInfo;" "data" "~Object;")))
      (let ((p (dex-sub-int position h)))
        (when (dex-if-lt p (java-self "inner" this))
          (java-return (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItem" "(I)~Object;" p)))
        (java-return (dex-iget-object
                       (dex-check-cast "~ListView$FixedViewInfo;"
                         (dex-invoke-virtual (java-field "footers") "~ArrayList;" "get" "(I)~Object;"
                           (dex-sub-int p (java-self "inner" this)))) "~ListView$FixedViewInfo;" "data"
                       "~Object;")))))
  (:method "getItemId" "(I)J" (position) (:public)
    (let ((p (dex-sub-int position (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I"))))
      (java-return (if (and (dex-if-gez p) (dex-if-lt p (java-self "inner" this)))
                     (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItemId" "(I)J" p)
                     (dex-int-to-long -1)))))
  (:method "hasStableIds" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "adapter"))
                        (dex-if-nez (dex-invoke-interface (java-field "adapter") "~ListAdapter;"
                                      "hasStableIds" "()Z"))))))
  (:method "getView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public)
    (let ((h (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I")))
      (when (dex-if-lt position h)
        (java-return (dex-iget-object
                       (dex-check-cast "~ListView$FixedViewInfo;"
                         (dex-invoke-virtual (java-field "headers") "~ArrayList;" "get" "(I)~Object;" position))
                       "~ListView$FixedViewInfo;" "view" "~View;")))
      (let ((p (dex-sub-int position h)))
        (when (dex-if-lt p (java-self "inner" this))
          (java-return (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getView"
                         "(I~View;~ViewGroup;)~View;" p convert-view parent)))
        (java-return (dex-iget-object
                       (dex-check-cast "~ListView$FixedViewInfo;"
                         (dex-invoke-virtual (java-field "footers") "~ArrayList;" "get" "(I)~Object;"
                           (dex-sub-int p (java-self "inner" this)))) "~ListView$FixedViewInfo;" "view"
                       "~View;")))))
  (:method "getItemViewType" "(I)I" (position) (:public)
    (let ((p (dex-sub-int position (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I"))))
      (java-return (if (and (dex-if-gez p) (dex-if-lt p (java-self "inner" this)))
                     (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItemViewType" "(I)I" p)
                     (dex-sget "~AdapterView;" "ITEM_VIEW_TYPE_HEADER_OR_FOOTER" "I")))))
  (:method "getViewTypeCount" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "adapter"))
                   (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getViewTypeCount" "()I")
                   1)))
  (:method "registerDataSetObserver" "(~DataSetObserver;)V" (observer) (:public)
    (when (dex-if-nez (java-field "adapter"))
      (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "registerDataSetObserver"
        "(~DataSetObserver;)V" observer)))
  (:method "unregisterDataSetObserver" "(~DataSetObserver;)V" (observer) (:public)
    (when (dex-if-nez (java-field "adapter"))
      (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "unregisterDataSetObserver"
        "(~DataSetObserver;)V" observer)))
  (:method "getFilter" "()~Filter;" () (:public)
    (java-return (if (dex-if-nez (java-field "isFilterable"))
                   (dex-invoke-interface (dex-check-cast "~Filterable;" (java-field "adapter")) "~Filterable;"
                     "getFilter" "()~Filter;")
                   0)))
  (:get "getWrappedAdapter" "adapter")
  (:method "lambda$removeHeader$0" "(~View;~ListView$FixedViewInfo;)Z" (v i) (:private :static :synthetic)
    (java-return (b2i (dex-if-eq (dex-iget-object i "~ListView$FixedViewInfo;" "view" "~View;") v))))
  (:method "lambda$removeFooter$1" "(~View;~ListView$FixedViewInfo;)Z" (v i) (:private :static :synthetic)
    (java-return (b2i (dex-if-eq (dex-iget-object i "~ListView$FixedViewInfo;" "view" "~View;") v)))))
(java-class "~HorizontalScrollView;"
  (:super "~FrameLayout;" :access (:public) :source t)
  (:fields "Z" (:private) "fillViewport" "smoothScrolling")
  (:field "drag" "~ScrollDrag;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "smoothScrolling" 1)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setDescendantFocusability" "(I)V"
      (dex-sget "~ViewGroup;" "FOCUS_AFTER_DESCENDANTS" "I"))
    (dex-invoke-virtual this :self "setWillNotDraw" "(Z)V" 0)
    (when (dex-if-nez attrs)
      (java-set-field "fillViewport"
        (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
          (dex-const-string "http://schemas.android.com/apk/res/android") (dex-const-string "fillViewport") 0)))
    (java-set-field "drag" (java-new "~ScrollDrag;" "(~View;~ScrollDrag$Target;Z)V" this
                             (java-new "~HorizontalScrollView$1;" "(~HorizontalScrollView;)V" this) 0)))
  (:method "one" "(~ViewGroup;)V" (g) (:private :static)
    (when (dex-if-gtz (dex-invoke-virtual g "~ViewGroup;" "getChildCount" "()I"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "HorizontalScrollView can host only one direct child")))))
  (:method "addView" "(~View;)V" (child) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;)V" child))
  (:method "addView" "(~View;I)V" (child index) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;I)V" child index))
  (:method "addView" "(~View;~ViewGroup$LayoutParams;)V" (child params) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;~ViewGroup$LayoutParams;)V" child params))
  (:method "addView" "(~View;I~ViewGroup$LayoutParams;)V" (child index params) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;I~ViewGroup$LayoutParams;)V" child index params))
  (:get "isFillViewport" "fillViewport")
  (:method "setFillViewport" "(Z)V" (fill-viewport) (:public)
    (when (dex-if-ne (java-field "fillViewport") fill-viewport)
      (progn
        (java-set-field "fillViewport" fill-viewport)
        (dex-invoke-virtual this :self "requestLayout" "()V"))))
  (:get "isSmoothScrollingEnabled" "smoothScrolling")
  (:set "setSmoothScrollingEnabled" "smoothScrolling" smooth-scrolling-enabled)
  (:method "getMaxScrollAmount" "()I" () (:public)
    (java-return (dex-float-to-int (dex-mul-float (dex-const-float #x3F000000)
                                     (dex-int-to-float (dex-invoke-virtual this :self "getWidth" "()I"))))))
  (:method "viewport" "()I" () (:private)
    (java-return (dex-sub-int
                   (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
                     (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                   (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
  (:method "getScrollRange" "()I" () (:private)
    (when (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I")) (java-return 0))
    (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)))
      (let ((lp (dex-check-cast "~ViewGroup$MarginLayoutParams;"
                  (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
        (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0
                       (dex-sub-int
                         (dex-add-int
                           (dex-add-int (dex-invoke-virtual c "~View;" "getWidth" "()I")
                             (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                           (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                         (java-self "viewport" this)))))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((w 0))
      (let ((h 0))
        (let ((state 0))
          (let ((c (if (dex-if-gtz (dex-invoke-virtual this :self "getChildCount" "()I"))
                     (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)
                     0)))
            (when (and
                    (dex-if-nez c)
                    (dex-if-ne (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                      (dex-sget "~View;" "GONE" "I")))
              (let ((lp (dex-check-cast "~ViewGroup$MarginLayoutParams;"
                          (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
                (let ((hs (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I" height-measure-spec
                            (dex-add-int
                              (dex-add-int
                                (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                                  (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                                (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                              (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                            (dex-iget lp "~ViewGroup$LayoutParams;" "height" "I"))))
                  (dex-invoke-virtual c "~View;" "measure" "(II)V"
                    (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" 0
                      (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")) hs)
                  (setq w (dex-add-int
                            (dex-add-int (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")
                              (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                            (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I")))
                  (setq h (dex-add-int
                            (dex-add-int (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")
                              (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                            (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I")))
                  (setq state (dex-invoke-virtual c "~View;" "getMeasuredState" "()I")))))
            (setq w (dex-invoke-static "~Math;" "max" "(II)I"
                      (dex-add-int (dex-add-int w (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                        (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                      (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")))
            (setq h (dex-invoke-static "~Math;" "max" "(II)I"
                      (dex-add-int (dex-add-int h (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                        (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                      (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
            (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
              (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" w width-measure-spec 0)
              (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" h height-measure-spec
                (dex-shl-int state (dex-sget "~View;" "MEASURED_HEIGHT_STATE_SHIFT" "I"))))
            (when (or
                    (or (dex-if-eqz c) (not (dex-if-nez (java-field "fillViewport"))))
                    (dex-if-eq (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" width-measure-spec)
                      (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")))
              (java-return))
            (let ((lp-2 (dex-check-cast "~ViewGroup$MarginLayoutParams;"
                          (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
              (let ((width (dex-sub-int
                             (dex-sub-int
                               (dex-sub-int
                                 (dex-sub-int (dex-invoke-virtual this :self "getMeasuredWidth" "()I")
                                   (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                                 (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                               (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                             (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))))
                (when (dex-if-lt (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I") width)
                  (let ((hs-2 (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I"
                                height-measure-spec
                                (dex-add-int
                                  (dex-add-int
                                    (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                                      (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                                    (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                                  (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                                (dex-iget lp-2 "~ViewGroup$LayoutParams;" "height" "I"))))
                    (dex-invoke-virtual c "~View;" "measure" "(II)V"
                      (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" width
                        (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")) hs-2))))))))))
  (:method "onLayout" "(ZIIII)V" (changed l t% r b) (:protected)
    (dex-invoke-super this "~FrameLayout;" "onLayout" "(ZIIII)V" changed l t% r b)
    (java-self "scrollTo" this (dex-invoke-virtual this :self "getScrollX" "()I")
      (dex-invoke-virtual this :self "getScrollY" "()I")))
  (:method "scrollTo" "(II)V" (x y) (:public)
    (when (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I"))
      (progn (dex-invoke-super this "~FrameLayout;" "scrollTo" "(II)V" x y) (java-return)))
    (dex-invoke-super this "~FrameLayout;" "scrollTo" "(II)V"
      (dex-invoke-static "~Math;" "max" "(II)I" 0
        (dex-invoke-static "~Math;" "min" "(II)I" (java-self "getScrollRange" this) x)) y))
  (:method "smoothScrollBy" "(II)V" (dx dy) (:public :final)
    (if (dex-if-nez (java-field "smoothScrolling"))
      (dex-invoke-virtual (java-field "drag") "~ScrollDrag;" "smoothScrollBy" "(I)V" dx)
      (dex-invoke-virtual this :self "scrollBy" "(II)V" dx dy)))
  (:method "smoothScrollTo" "(II)V" (x y) (:public :final)
    (java-self "smoothScrollBy" this (dex-sub-int x (dex-invoke-virtual this :self "getScrollX" "()I"))
      (dex-sub-int y (dex-invoke-virtual this :self "getScrollY" "()I"))))
  (:delegate "fling" "(I)V" (velocity-x) "drag")
  (:method "fullScroll" "(I)Z" (direction) (:public)
    (java-return (java-self "scrollToEdge" this
                   (if (dex-if-eq direction (dex-sget "~View;" "FOCUS_RIGHT" "I"))
                     (java-self "getScrollRange" this)
                     0))))
  (:method "pageScroll" "(I)Z" (direction) (:public)
    (java-return (java-self "scrollToEdge" this
                   (dex-add-int (dex-invoke-virtual this :self "getScrollX" "()I")
                     (if (dex-if-eq direction (dex-sget "~View;" "FOCUS_RIGHT" "I"))
                       (java-self "viewport" this)
                       (dex-neg-int (java-self "viewport" this)))))))
  (:method "arrowScroll" "(I)Z" (direction) (:public)
    (java-return (java-self "scrollToEdge" this
                   (dex-add-int (dex-invoke-virtual this :self "getScrollX" "()I")
                     (if (dex-if-eq direction (dex-sget "~View;" "FOCUS_RIGHT" "I"))
                       (dex-div-int (java-self "getMaxScrollAmount" this) 5)
                       (dex-div-int (dex-neg-int (java-self "getMaxScrollAmount" this)) 5))))))
  (:method "scrollToEdge" "(I)Z" (x) (:private)
    (let ((target (dex-invoke-static "~Math;" "max" "(II)I" 0
                    (dex-invoke-static "~Math;" "min" "(II)I" (java-self "getScrollRange" this) x))))
      (when (dex-if-eq target (dex-invoke-virtual this :self "getScrollX" "()I")) (java-return 0))
      (java-self "smoothScrollTo" this target (dex-invoke-virtual this :self "getScrollY" "()I"))
      (java-return 1)))
  (:method "dispatchKeyEvent" "(~KeyEvent;)Z" (event) (:public)
    (java-return (b2i (or
                        (dex-if-nez (dex-invoke-super this "~FrameLayout;" "dispatchKeyEvent" "(~KeyEvent;)Z"
                                      event))
                        (dex-if-nez (java-self "executeKeyEvent" this event))))))
  (:method "executeKeyEvent" "(~KeyEvent;)Z" (event) (:public)
    (when (dex-if-ne (dex-invoke-virtual event "~KeyEvent;" "getAction" "()I")
            (dex-sget "~KeyEvent;" "ACTION_DOWN" "I"))
      (java-return 0))
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual event "~KeyEvent;" "getKeyCode" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((21) case-3) ((22) case-4) ((62) case-5) (:default case-6))
          case-3
          (java-return (if (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isAltPressed" "()Z"))
                         (java-self "fullScroll" this (dex-sget "~View;" "FOCUS_LEFT" "I"))
                         (java-self "arrowScroll" this (dex-sget "~View;" "FOCUS_LEFT" "I"))))
          case-4
          (java-return (if (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isAltPressed" "()Z"))
                         (java-self "fullScroll" this (dex-sget "~View;" "FOCUS_RIGHT" "I"))
                         (java-self "arrowScroll" this (dex-sget "~View;" "FOCUS_RIGHT" "I"))))
          case-5
          (java-return (java-self "pageScroll" this
                         (if (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isShiftPressed" "()Z"))
                           (dex-sget "~View;" "FOCUS_LEFT" "I")
                           (dex-sget "~View;" "FOCUS_RIGHT" "I"))))
          case-6
          (java-return 0)))))
  (:method "onInterceptTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (java-return (dex-invoke-virtual (java-field "drag") "~ScrollDrag;" "intercept" "(~MotionEvent;)Z" ev)))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (java-return (dex-invoke-virtual (java-field "drag") "~ScrollDrag;" "touch" "(~MotionEvent;)Z" ev)))
  (:method "computeHorizontalScrollRange" "()I" () (:protected)
    (when (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I"))
      (java-return (java-self "viewport" this)))
    (java-return (dex-invoke-static "~Math;" "max" "(II)I" (java-self "viewport" this)
                   (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0) "~View;"
                     "getRight" "()I"))))
  (:method "computeHorizontalScrollOffset" "()I" () (:protected)
    (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0
                   (dex-invoke-super this "~FrameLayout;" "computeHorizontalScrollOffset" "()I"))))
  (:method "requestChildRectangleOnScreen" "(~View;~Rect;Z)Z" (child rectangle immediate) (:public)
    (let ((left (dex-sub-int
                  (dex-add-int (dex-invoke-virtual child "~View;" "getLeft" "()I")
                    (dex-iget rectangle "~Rect;" "left" "I"))
                  (dex-invoke-virtual this :self "getScrollX" "()I"))))
      (let ((right (dex-sub-int
                     (dex-add-int (dex-invoke-virtual child "~View;" "getLeft" "()I")
                       (dex-iget rectangle "~Rect;" "right" "I"))
                     (dex-invoke-virtual this :self "getScrollX" "()I"))))
        (let ((delta (if (dex-if-ltz left)
                       left
                       (if (dex-if-gt right (java-self "viewport" this))
                         (dex-invoke-static "~Math;" "min" "(II)I"
                           (dex-sub-int right (java-self "viewport" this)) left)
                         0))))
          (when (dex-if-eqz delta) (java-return 0))
          (if (dex-if-nez immediate)
            (dex-invoke-virtual this :self "scrollBy" "(II)V" delta 0)
            (java-self "smoothScrollBy" this delta 0))
          (java-return 1)))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~HorizontalScrollView$1;"
  (:super "~Object;" :interfaces ("~ScrollDrag$Target;") :source t)
  (:field "this$0" "~HorizontalScrollView;" (:final :synthetic))
  (:method "<init>" "(~HorizontalScrollView;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "position" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "this$0") "~HorizontalScrollView;" "getScrollX" "()I")))
  (:method "range" "()I" () (:public)
    (java-return (dex-invoke-direct (java-field "this$0") "~HorizontalScrollView;" "getScrollRange" "()I")))
  (:method "scrollToPosition" "(I)V" (position) (:public)
    (dex-invoke-virtual (java-field "this$0") "~HorizontalScrollView;" "scrollTo" "(II)V" position
      (dex-invoke-virtual (java-field "this$0") "~HorizontalScrollView;" "getScrollY" "()I"))))
(java-class "~ImageButton;"
  (:super "~ImageView;" :access (:public) :source t)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~ImageView;" "<init>" "(~Context;~AttributeSet;I)V" context attrs def-style-attr)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setClickable" "(Z)V" 1))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~ImageView;"
  (:super "~View;" :access (:public) :source t)
  (:field "drawable" "~Drawable;" (:private))
  (:field "scaleType" "~ImageView$ScaleType;" (:private))
  (:field "matrix" "~Matrix;" (:private :final))
  (:field "level" "I" (:private))
  (:field "tint" "~ColorStateList;" (:private))
  (:field "tintMode" "~PorterDuff$Mode;" (:private))
  (:field "colorFilter" "~ColorFilter;" (:private))
  (:field "adjustViewBounds" "Z" (:private))
  (:fields "I" (:private) "maxWidth" "maxHeight")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;)V" context)
    (java-set-field "scaleType" (dex-sget-object "~ImageView$ScaleType;" "FIT_CENTER" "~ImageView$ScaleType;"))
    (java-set-field "matrix" (java-new "~Matrix;" "()V"))
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxHeight" (dex-sget "~Integer;" "MAX_VALUE" "I")))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "scaleType" (dex-sget-object "~ImageView$ScaleType;" "FIT_CENTER" "~ImageView$ScaleType;"))
    (java-set-field "matrix" (java-new "~Matrix;" "()V"))
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxHeight" (dex-sget "~Integer;" "MAX_VALUE" "I")))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;~AttributeSet;I)V" context attrs def-style-attr)
    (java-set-field "scaleType" (dex-sget-object "~ImageView$ScaleType;" "FIT_CENTER" "~ImageView$ScaleType;"))
    (java-set-field "matrix" (java-new "~Matrix;" "()V"))
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxHeight" (dex-sget "~Integer;" "MAX_VALUE" "I")))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "scaleType" (dex-sget-object "~ImageView$ScaleType;" "FIT_CENTER" "~ImageView$ScaleType;"))
    (java-set-field "matrix" (java-new "~Matrix;" "()V"))
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxHeight" (dex-sget "~Integer;" "MAX_VALUE" "I")))
  (:method "setImageDrawable" "(~Drawable;)V" (drawable) (:public)
    (when (and (dex-if-nez (java-field "drawable")) (dex-if-ne (java-field "drawable") drawable))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setCallback" "(~Drawable$Callback;)V" 0))
    (java-set-field "drawable" drawable)
    (when (dex-if-nez drawable)
      (progn
        (dex-invoke-virtual drawable "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (dex-invoke-virtual drawable "~Drawable;" "setLevel" "(I)Z" (java-field "level"))
        (when (dex-if-nez (dex-invoke-virtual drawable "~Drawable;" "isStateful" "()Z"))
          (dex-invoke-virtual drawable "~Drawable;" "setState" "([I)Z"
            (dex-invoke-virtual this :self "getDrawableState" "()[I")))
        (when (dex-if-nez (java-field "tint"))
          (dex-invoke-virtual drawable "~Drawable;" "setTintList" "(~ColorStateList;)V" (java-field "tint")))
        (when (dex-if-nez (java-field "tintMode"))
          (dex-invoke-virtual drawable "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V"
            (java-field "tintMode")))
        (when (dex-if-nez (java-field "colorFilter"))
          (dex-invoke-virtual drawable "~Drawable;" "setColorFilter" "(~ColorFilter;)V"
            (java-field "colorFilter")))))
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getDrawable" "drawable")
  (:method "setImageResource" "(I)V" (res-id) (:public)
    (java-self "setImageDrawable" this
      (if (dex-if-nez res-id)
        (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;"
          "getDrawable" "(I)~Drawable;" res-id)
        0)))
  (:method "setImageBitmap" "(~Bitmap;)V" (bm) (:public)
    (java-self "setImageDrawable" this
      (if (dex-if-nez bm)
        (java-new "~BitmapDrawable;" "(~Resources;~Bitmap;)V"
          (dex-invoke-virtual this :self "getResources" "()~Resources;") bm)
        0)))
  (:method "setImageURI" "(~Uri;)V" (uri) (:public)
    (let ((d 0))
      (when (dex-if-nez uri)
        (dex-try-with ((in (dex-invoke-virtual
                             (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;")
                               "~Context;" "getContentResolver" "()~ContentResolver;") "~ContentResolver;"
                             "openInputStream" "(~Uri;)~InputStream;" uri)))
          (let ((bm (if (dex-if-nez in)
                      (dex-invoke-static "~BitmapFactory;" "decodeStream" "(~InputStream;)~Bitmap;" in)
                      0)))
            (when (dex-if-nez bm)
              (setq d (java-new "~BitmapDrawable;" "(~Resources;~Bitmap;)V"
                        (dex-invoke-virtual this :self "getResources" "()~Resources;") bm))))
          (:catch ("~Exception;") e
            (dex-invoke-static "~Log;" "w" "(~String;~String;~Throwable;)I" (dex-const-string "ImageView")
              (java-string "Unable to open content: " ("~Object;" uri)) e))))
      (java-self "setImageDrawable" this d)))
  (:method "setImageLevel" "(I)V" (level) (:public)
    (java-set-field "level" level)
    (when (dex-if-nez (java-field "drawable"))
      (progn
        (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setLevel" "(I)Z" level)
        (dex-invoke-virtual this :self "invalidate" "()V"))))
  (:method "setScaleType" "(~ImageView$ScaleType;)V" (scale-type) (:public)
    (when (dex-if-eqz scale-type) (dex-throw (java-new "~NullPointerException;" "()V")))
    (java-set-field "scaleType" scale-type)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getScaleType" "scaleType")
  (:get "getImageMatrix" "matrix")
  (:method "setImageMatrix" "(~Matrix;)V" (matrix) (:public)
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "set" "(~Matrix;)V" matrix)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "setImageTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "tint" tint)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:get "getImageTintList" "tint")
  (:method "setImageTintMode" "(~PorterDuff$Mode;)V" (tint-mode) (:public)
    (java-set-field "tintMode" tint-mode)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" tint-mode)))
  (:get "getImageTintMode" "tintMode")
  (:method "setColorFilter" "(I)V" (color) (:public :final)
    (dex-invoke-virtual this :self "setColorFilter" "(I~PorterDuff$Mode;)V" color
      (dex-sget-object "~PorterDuff$Mode;" "SRC_ATOP" "~PorterDuff$Mode;")))
  (:method "setColorFilter" "(I~PorterDuff$Mode;)V" (color mode) (:public :final)
    (dex-invoke-virtual this :self "setColorFilter" "(~ColorFilter;)V"
      (java-new "Landroid/graphics/PorterDuffColorFilter;" "(I~PorterDuff$Mode;)V" color mode)))
  (:method "setColorFilter" "(~ColorFilter;)V" (cf) (:public)
    (java-set-field "colorFilter" cf)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setColorFilter" "(~ColorFilter;)V" cf))
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "clearColorFilter" "()V" () (:public :final)
    (dex-invoke-virtual this :self "setColorFilter" "(~ColorFilter;)V" 0))
  (:get "getColorFilter" "colorFilter")
  (:method "onAnimationStart" "()V" () (:protected))
  (:method "onAnimationEnd" "()V" () (:protected))
  (:method "drawableStateChanged" "()V" () (:protected)
    (dex-invoke-super this "~View;" "drawableStateChanged" "()V")
    (when (and
            (and
              (dex-if-nez (java-field "drawable"))
              (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;" "isStateful" "()Z")))
            (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setState" "([I)Z"
                          (dex-invoke-virtual this :self "getDrawableState" "()[I"))))
      (dex-invoke-virtual this :self "invalidateDrawable" "(~Drawable;)V" (java-field "drawable"))))
  (:method "verifyDrawable" "(~Drawable;)Z" (dr) (:protected)
    (java-return (b2i (or
                        (dex-if-eq (java-field "drawable") dr)
                        (dex-if-nez (dex-invoke-super this "~View;" "verifyDrawable" "(~Drawable;)Z" dr))))))
  (:method "setAdjustViewBounds" "(Z)V" (adjust-view-bounds) (:public)
    (java-set-field "adjustViewBounds" adjust-view-bounds)
    (when (dex-if-nez adjust-view-bounds)
      (java-self "setScaleType" this
        (dex-sget-object "~ImageView$ScaleType;" "FIT_CENTER" "~ImageView$ScaleType;")))
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getAdjustViewBounds" "adjustViewBounds")
  (:method "setMaxWidth" "(I)V" (max-width) (:public)
    (java-set-field "maxWidth" max-width)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getMaxWidth" "maxWidth")
  (:method "setMaxHeight" "(I)V" (max-height) (:public)
    (java-set-field "maxHeight" max-height)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getMaxHeight" "maxHeight")
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((w (if (dex-if-nez (java-field "drawable"))
               (dex-invoke-static "~Math;" "max" "(II)I" 1
                 (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getIntrinsicWidth" "()I"))
               0)))
      (let ((h (if (dex-if-nez (java-field "drawable"))
                 (dex-invoke-static "~Math;" "max" "(II)I" 1
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getIntrinsicHeight" "()I"))
                 0)))
        (let ((pad-w (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                       (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
          (let ((pad-h (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                         (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
            (let ((wmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" width-measure-spec)))
              (let ((hmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" height-measure-spec)))
                (when (and
                        (and (and (dex-if-nez (java-field "adjustViewBounds")) (dex-if-gtz w)) (dex-if-gtz h))
                        (or
                          (dex-if-ne wmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                          (dex-if-ne hmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
                  (let ((ratio (dex-div-float (dex-int-to-float w) (dex-int-to-float h))))
                    (let ((ws (java-static "resolveAdjusted" (dex-add-int w pad-w) (java-field "maxWidth")
                                width-measure-spec)))
                      (let ((hs (java-static "resolveAdjusted" (dex-add-int h pad-h) (java-field "maxHeight")
                                  height-measure-spec)))
                        (when (dex-if-ne wmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                          (let ((nw (dex-add-int
                                      (dex-invoke-static "~Math;" "round" "(F)I"
                                        (dex-mul-float (dex-int-to-float (dex-sub-int hs pad-h)) ratio)) pad-w)))
                            (when (or
                                    (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                                    (dex-if-le nw ws))
                              (setq ws (java-static "resolveAdjusted" nw (java-field "maxWidth")
                                         width-measure-spec)))))
                        (when (and
                                (dex-if-ne hmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                                (dex-if-gtz (dex-cmpl-float
                                              (dex-invoke-static "~Math;" "abs" "(F)F"
                                                (dex-sub-float
                                                  (dex-div-float (dex-int-to-float (dex-sub-int ws pad-w))
                                                    (dex-int-to-float (dex-invoke-static "~Math;" "max"
                                                                        "(II)I" 1 (dex-sub-int hs pad-h))))
                                                  ratio)) (dex-const-float #x33D6BF95))))
                          (let ((nh (dex-add-int
                                      (dex-invoke-static "~Math;" "round" "(F)I"
                                        (dex-div-float (dex-int-to-float (dex-sub-int ws pad-w)) ratio)) pad-h)))
                            (setq hs (java-static "resolveAdjusted" nh (java-field "maxHeight")
                                       height-measure-spec))))
                        (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
                          (dex-invoke-static "~Math;" "max" "(II)I" ws
                            (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I"))
                          (dex-invoke-static "~Math;" "max" "(II)I" hs
                            (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
                        (java-return)))))
                (setq w (dex-invoke-static "~Math;" "max" "(II)I"
                          (dex-invoke-static "~Math;" "min" "(II)I" (dex-add-int w pad-w)
                            (java-field "maxWidth"))
                          (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")))
                (setq h (dex-invoke-static "~Math;" "max" "(II)I"
                          (dex-invoke-static "~Math;" "min" "(II)I" (dex-add-int h pad-h)
                            (java-field "maxHeight"))
                          (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
                (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
                  (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" w width-measure-spec 0)
                  (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" h height-measure-spec 0)))))))))
  (:method "resolveAdjusted" "(III)I" (desired max spec) (:private :static)
    (let ((size (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" spec)))
      (java-return (block switch-1
                     (let ((%switch-2 (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" spec)))
                       (tagbody
                         (dex-sparse-switch %switch-2 ((1073741824) case-3) ((-2147483648) case-4)
                           (:default case-5))
                         case-3
                         (return-from switch-1 size)
                         case-4
                         (return-from switch-1 (dex-invoke-static "~Math;" "min" "(II)I"
                                                 (dex-invoke-static "~Math;" "min" "(II)I" desired size) max))
                         case-5
                         (return-from switch-1 (dex-invoke-static "~Math;" "min" "(II)I" desired max))))))))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected)
    (when (dex-if-eqz (java-field "drawable")) (java-return))
    (let ((vw (dex-sub-int
                (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
                  (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
      (let ((vh (dex-sub-int
                  (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
                    (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                  (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
        (let ((dw (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getIntrinsicWidth" "()I")))
          (let ((dh (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getIntrinsicHeight" "()I")))
            (dex-invoke-virtual canvas "~Canvas;" "save" "()I")
            (dex-invoke-virtual canvas "~Canvas;" "clipRect" "(IIII)Z"
              (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                (dex-invoke-virtual this :self "getScrollX" "()I"))
              (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                (dex-invoke-virtual this :self "getScrollY" "()I"))
              (dex-add-int
                (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                  (dex-invoke-virtual this :self "getScrollX" "()I")) vw)
              (dex-add-int
                (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                  (dex-invoke-virtual this :self "getScrollY" "()I")) vh))
            (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
              (dex-int-to-float (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
              (dex-int-to-float (dex-invoke-virtual this :self "getPaddingTop" "()I")))
            (if (or
                  (or (dex-if-lez dw) (dex-if-lez dh))
                  (dex-if-eq (java-field "scaleType")
                    (dex-sget-object "~ImageView$ScaleType;" "FIT_XY" "~ImageView$ScaleType;")))
              (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setBounds" "(IIII)V" 0 0 vw vh)
              (progn
                (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setBounds" "(IIII)V" 0 0 dw dh)
                (let ((m (java-new "~Matrix;" "()V")))
                  (block break-1
                    (let ((%switch-2 (dex-invoke-virtual (java-field "scaleType") "~ImageView$ScaleType;"
                                       "ordinal" "()I")))
                      (tagbody
                        (dex-sparse-switch %switch-2 ((0) case-3) ((5) case-4) ((6) case-5) ((7) case-6)
                          (:default case-7))
                        case-3
                        (dex-invoke-virtual m "~Matrix;" "set" "(~Matrix;)V" (java-field "matrix"))
                        (return-from break-1)
                        case-4
                        (dex-invoke-virtual m "~Matrix;" "setTranslate" "(FF)V"
                          (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I"
                                              (dex-mul-float (dex-int-to-float (dex-sub-int vw dw))
                                                (dex-const-float #x3F000000))))
                          (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I"
                                              (dex-mul-float (dex-int-to-float (dex-sub-int vh dh))
                                                (dex-const-float #x3F000000)))))
                        (return-from break-1)
                        case-5
                        (let ((s (dex-invoke-static "~Math;" "max" "(FF)F"
                                   (dex-div-float (dex-int-to-float vw) (dex-int-to-float dw))
                                   (dex-div-float (dex-int-to-float vh) (dex-int-to-float dh)))))
                          (dex-invoke-virtual m "~Matrix;" "setScale" "(FF)V" s s)
                          (dex-invoke-virtual m "~Matrix;" "postTranslate" "(FF)Z"
                            (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I"
                                                (dex-mul-float
                                                  (dex-sub-float (dex-int-to-float vw)
                                                    (dex-mul-float (dex-int-to-float dw) s))
                                                  (dex-const-float #x3F000000))))
                            (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I"
                                                (dex-mul-float
                                                  (dex-sub-float (dex-int-to-float vh)
                                                    (dex-mul-float (dex-int-to-float dh) s))
                                                  (dex-const-float #x3F000000))))))
                        (return-from break-1)
                        case-6
                        (let ((s-2 (dex-invoke-static "~Math;" "min" "(FF)F" (dex-const-float #x3F800000)
                                     (dex-invoke-static "~Math;" "min" "(FF)F"
                                       (dex-div-float (dex-int-to-float vw) (dex-int-to-float dw))
                                       (dex-div-float (dex-int-to-float vh) (dex-int-to-float dh))))))
                          (dex-invoke-virtual m "~Matrix;" "setScale" "(FF)V" s-2 s-2)
                          (dex-invoke-virtual m "~Matrix;" "postTranslate" "(FF)Z"
                            (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I"
                                                (dex-mul-float
                                                  (dex-sub-float (dex-int-to-float vw)
                                                    (dex-mul-float (dex-int-to-float dw) s-2))
                                                  (dex-const-float #x3F000000))))
                            (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I"
                                                (dex-mul-float
                                                  (dex-sub-float (dex-int-to-float vh)
                                                    (dex-mul-float (dex-int-to-float dh) s-2))
                                                  (dex-const-float #x3F000000))))))
                        (return-from break-1)
                        case-7
                        (dex-invoke-virtual m "~Matrix;" "setRectToRect"
                          "(~RectF;~RectF;~Matrix$ScaleToFit;)Z"
                          (java-new "~RectF;" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0)
                            (dex-int-to-float dw) (dex-int-to-float dh))
                          (java-new "~RectF;" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0)
                            (dex-int-to-float vw) (dex-int-to-float vh))
                          (if (dex-if-eq (java-field "scaleType")
                                (dex-sget-object "~ImageView$ScaleType;" "FIT_START" "~ImageView$ScaleType;"))
                            (dex-sget-object "~Matrix$ScaleToFit;" "START" "~Matrix$ScaleToFit;")
                            (if (dex-if-eq (java-field "scaleType")
                                  (dex-sget-object "~ImageView$ScaleType;" "FIT_END" "~ImageView$ScaleType;"))
                              (dex-sget-object "~Matrix$ScaleToFit;" "END" "~Matrix$ScaleToFit;")
                              (dex-sget-object "~Matrix$ScaleToFit;" "CENTER" "~Matrix$ScaleToFit;"))))
                        (return-from break-1))))
                  (dex-invoke-virtual canvas "~Canvas;" "concat" "(~Matrix;)V" m))))
            (dex-invoke-virtual (java-field "drawable") "~Drawable;" "draw" "(~Canvas;)V" canvas)
            (dex-invoke-virtual canvas "~Canvas;" "restore" "()V"))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~ImageView$ScaleType;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~ImageView;")
  (:enums "MATRIX" "FIT_XY" "FIT_START" "FIT_CENTER" "FIT_END" "CENTER" "CENTER_CROP" "CENTER_INSIDE")
  (:field "$VALUES" "[~ImageView$ScaleType;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "MATRIX" :self (java-new :self "(~String;I)V" (dex-const-string "MATRIX") 0))
    (dex-sput-object :self "FIT_XY" :self (java-new :self "(~String;I)V" (dex-const-string "FIT_XY") 1))
    (dex-sput-object :self "FIT_START" :self (java-new :self "(~String;I)V" (dex-const-string "FIT_START") 2))
    (dex-sput-object :self "FIT_CENTER"
      :self (java-new :self "(~String;I)V" (dex-const-string "FIT_CENTER") 3))
    (dex-sput-object :self "FIT_END" :self (java-new :self "(~String;I)V" (dex-const-string "FIT_END") 4))
    (dex-sput-object :self "CENTER" :self (java-new :self "(~String;I)V" (dex-const-string "CENTER") 5))
    (dex-sput-object :self "CENTER_CROP"
      :self (java-new :self "(~String;I)V" (dex-const-string "CENTER_CROP") 6))
    (dex-sput-object :self "CENTER_INSIDE"
      :self (java-new :self "(~String;I)V" (dex-const-string "CENTER_INSIDE") 7))
    (let ((%values (dex-new-array "[~ImageView$ScaleType;" 8)))
      (dex-aput-object %values 0 (dex-sget-object :self "MATRIX" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "FIT_XY" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "FIT_START" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "FIT_CENTER" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "FIT_END" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "CENTER" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "CENTER_CROP" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "CENTER_INSIDE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~LinearLayout;"
  (:super "~ViewGroup;" :access (:public) :source t)
  (:consts ("HORIZONTAL" 0) ("VERTICAL" 1) ("SHOW_DIVIDER_NONE" 0) ("SHOW_DIVIDER_BEGINNING" 1)
    ("SHOW_DIVIDER_MIDDLE" 2) ("SHOW_DIVIDER_END" 4))
  (:field "NS" "~String;" (:private :static :final)
    (dex-const-string "http://schemas.android.com/apk/res/android"))
  (:fields "I" (:private) "orientation" "gravity")
  (:field "weightSum" "F" (:private))
  (:fields "Z" (:private) "baselineAligned" "measureWithLargestChild")
  (:fields "I" (:private) "baselineAlignedChildIndex" "showDividers" "dividerPadding")
  (:field "divider" "~Drawable;" (:private))
  (:field "totalLength" "I" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;)V" context)
    (java-set-field "orientation" (java-sget "HORIZONTAL"))
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "weightSum" (dex-int-to-float -1))
    (java-set-field "baselineAligned" 1)
    (java-set-field "baselineAlignedChildIndex" -1))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "orientation" (java-sget "HORIZONTAL"))
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "weightSum" (dex-int-to-float -1))
    (java-set-field "baselineAligned" 1)
    (java-set-field "baselineAlignedChildIndex" -1)
    (java-self "init" this attrs))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;I)V" context attrs def-style-attr)
    (java-set-field "orientation" (java-sget "HORIZONTAL"))
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "weightSum" (dex-int-to-float -1))
    (java-set-field "baselineAligned" 1)
    (java-set-field "baselineAlignedChildIndex" -1)
    (java-self "init" this attrs))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "orientation" (java-sget "HORIZONTAL"))
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "weightSum" (dex-int-to-float -1))
    (java-set-field "baselineAligned" 1)
    (java-set-field "baselineAlignedChildIndex" -1)
    (java-self "init" this attrs))
  (:method "init" "(~AttributeSet;)V" (attrs) (:private)
    (when (dex-if-eqz attrs) (java-return))
    (java-set-field "orientation"
      (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue" "(~String;~String;I)I"
        (java-sget "NS") (dex-const-string "orientation") (java-field "orientation")))
    (let ((g (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue" "(~String;~String;I)I"
               (java-sget "NS") (dex-const-string "gravity") -1)))
      (when (dex-if-ne g -1) (java-self "setGravity" this g))
      (java-set-field "weightSum"
        (dex-invoke-interface attrs "~AttributeSet;" "getAttributeFloatValue" "(~String;~String;F)F"
          (java-sget "NS") (dex-const-string "weightSum") (dex-int-to-float -1)))
      (java-set-field "baselineAligned"
        (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
          (java-sget "NS") (dex-const-string "baselineAligned") 1))))
  (:method "setOrientation" "(I)V" (orientation) (:public)
    (when (dex-if-ne (java-field "orientation") orientation)
      (progn (java-set-field "orientation" orientation) (dex-invoke-virtual this :self "requestLayout" "()V"))))
  (:get "getOrientation" "orientation")
  (:method "setGravity" "(I)V" (gravity) (:public)
    (when (dex-if-eqz (dex-and-int gravity (dex-sget "~Gravity;" "RELATIVE_HORIZONTAL_GRAVITY_MASK" "I")))
      (setq gravity (dex-or-int gravity (dex-sget "~Gravity;" "START" "I"))))
    (when (dex-if-eqz (dex-and-int gravity (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I")))
      (setq gravity (dex-or-int gravity (dex-sget "~Gravity;" "TOP" "I"))))
    (when (dex-if-ne (java-field "gravity") gravity)
      (progn (java-set-field "gravity" gravity) (dex-invoke-virtual this :self "requestLayout" "()V"))))
  (:get "getGravity" "gravity")
  (:method "setHorizontalGravity" "(I)V" (horizontal-gravity) (:public)
    (java-self "setGravity" this
      (dex-or-int
        (dex-and-int (java-field "gravity")
          (dex-not-int (dex-sget "~Gravity;" "RELATIVE_HORIZONTAL_GRAVITY_MASK" "I")))
        (dex-and-int horizontal-gravity (dex-sget "~Gravity;" "RELATIVE_HORIZONTAL_GRAVITY_MASK" "I")))))
  (:method "setVerticalGravity" "(I)V" (vertical-gravity) (:public)
    (java-self "setGravity" this
      (dex-or-int
        (dex-and-int (java-field "gravity") (dex-not-int (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I")))
        (dex-and-int vertical-gravity (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I")))))
  (:method "setWeightSum" "(F)V" (weight-sum) (:public)
    (java-set-field "weightSum" (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0) weight-sum)))
  (:get "getWeightSum" "weightSum")
  (:set "setBaselineAligned" "baselineAligned" baseline-aligned)
  (:get "isBaselineAligned" "baselineAligned")
  (:set "setBaselineAlignedChildIndex" "baselineAlignedChildIndex" i)
  (:get "getBaselineAlignedChildIndex" "baselineAlignedChildIndex")
  (:set "setMeasureWithLargestChildEnabled" "measureWithLargestChild" enabled)
  (:get "isMeasureWithLargestChildEnabled" "measureWithLargestChild")
  (:method "setDividerDrawable" "(~Drawable;)V" (divider) (:public)
    (java-set-field "divider" divider)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getDividerDrawable" "divider")
  (:method "setShowDividers" "(I)V" (show-dividers) (:public)
    (java-set-field "showDividers" show-dividers)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getShowDividers" "showDividers")
  (:set "setDividerPadding" "dividerPadding" padding)
  (:get "getDividerPadding" "dividerPadding")
  (:method "onFinishInflate" "()V" () (:protected))
  (:method "generateDefaultLayoutParams" "()~LinearLayout$LayoutParams;" () (:protected)
    (java-return (if (dex-if-eq (java-field "orientation") (java-sget "HORIZONTAL"))
                   (java-new "~LinearLayout$LayoutParams;" "(II)V"
                     (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I")
                     (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I"))
                   (java-new "~LinearLayout$LayoutParams;" "(II)V"
                     (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")
                     (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I")))))
  (:method "generateLayoutParams" "(~AttributeSet;)~LinearLayout$LayoutParams;" (attrs) (:public)
    (java-return (java-new "~LinearLayout$LayoutParams;" "(~Context;~AttributeSet;)V"
                   (dex-invoke-virtual this :self "getContext" "()~Context;") attrs)))
  (:method "generateLayoutParams" "(~ViewGroup$LayoutParams;)~ViewGroup$LayoutParams;" (lp) (:protected)
    :form
    (let ((l 0) (m 0))
      (block method
        (when (java-instance l "~LinearLayout$LayoutParams;" lp)
          (java-return (java-new "~LinearLayout$LayoutParams;" "(~LinearLayout$LayoutParams;)V" l)))
        (when (java-instance m "~ViewGroup$MarginLayoutParams;" lp)
          (java-return (java-new "~LinearLayout$LayoutParams;" "(~ViewGroup$MarginLayoutParams;)V" m)))
        (java-return (java-new "~LinearLayout$LayoutParams;" "(~ViewGroup$LayoutParams;)V" lp)))))
  (:method "checkLayoutParams" "(~ViewGroup$LayoutParams;)Z" (p) (:protected)
    (java-return (b2i (dex-if-nez (dex-instance-of p "~LinearLayout$LayoutParams;")))))
  (:method "vertical" "()Z" () (:private)
    (java-return (b2i (dex-if-eq (java-field "orientation") (java-sget "VERTICAL")))))
  (:method "main" "(~View;)I" (c) (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")
                   (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I"))))
  (:method "cross" "(~View;)I" (c) (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")
                   (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I"))))
  (:method "mainMargins" "(~LinearLayout$LayoutParams;)I" (lp) (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-add-int (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I")
                     (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                   (dex-add-int (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I")
                     (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I")))))
  (:method "crossMargins" "(~LinearLayout$LayoutParams;)I" (lp) (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-add-int (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I")
                     (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                   (dex-add-int (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I")
                     (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I")))))
  (:method "mainPadding" "()I" () (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                     (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                   (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                     (dex-invoke-virtual this :self "getPaddingRight" "()I")))))
  (:method "crossPadding" "()I" () (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                     (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                   (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                     (dex-invoke-virtual this :self "getPaddingBottom" "()I")))))
  (:method "mainDim" "(~LinearLayout$LayoutParams;)I" (lp) (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-iget lp "~ViewGroup$LayoutParams;" "height" "I")
                   (dex-iget lp "~ViewGroup$LayoutParams;" "width" "I"))))
  (:method "crossDim" "(~LinearLayout$LayoutParams;)I" (lp) (:private)
    (java-return (if (dex-if-nez (java-self "vertical" this))
                   (dex-iget lp "~ViewGroup$LayoutParams;" "width" "I")
                   (dex-iget lp "~ViewGroup$LayoutParams;" "height" "I"))))
  (:method "measure" "(~View;III)V" (c main-spec main-used cross-spec) (:private)
    (if (dex-if-nez (java-self "vertical" this))
      (dex-invoke-virtual this :self "measureChildWithMargins" "(~View;IIII)V" c cross-spec 0 main-spec
        main-used)
      (dex-invoke-virtual this :self "measureChildWithMargins" "(~View;IIII)V" c main-spec main-used
        cross-spec 0)))
  (:method "measureExact" "(~View;II)V" (c main-size cross-spec) (:private)
    (let ((lp (dex-check-cast "~LinearLayout$LayoutParams;"
                (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
      (let ((m (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                 (dex-invoke-static "~Math;" "max" "(II)I" 0 main-size)
                 (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
        (let ((x (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I" cross-spec
                   (dex-add-int (java-self "crossPadding" this) (java-self "crossMargins" this lp))
                   (java-self "crossDim" this lp))))
          (if (dex-if-nez (java-self "vertical" this))
            (dex-invoke-virtual c "~View;" "measure" "(II)V" x m)
            (dex-invoke-virtual c "~View;" "measure" "(II)V" m x))))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((main-spec (if (dex-if-nez (java-self "vertical" this)) height-measure-spec width-measure-spec)))
      (let ((cross-spec (if (dex-if-nez (java-self "vertical" this)) width-measure-spec height-measure-spec)))
        (let ((main-exact (b2i (dex-if-eq (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" main-spec)
                                 (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")))))
          (let ((count (dex-invoke-virtual this :self "getChildCount" "()I")))
            (let ((max-cross 0))
              (let ((state 0))
                (let ((total-weight (dex-int-to-float 0)))
                  (let ((match-cross 0))
                    (java-set-field "totalLength" 0)
                    (let* ((i 0))
                      (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
                        (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
                          (when (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                                  (dex-sget "~View;" "GONE" "I"))
                            (return-from continue))
                          (let ((lp (dex-check-cast "~LinearLayout$LayoutParams;"
                                      (dex-invoke-virtual c "~View;" "getLayoutParams"
                                        "()~ViewGroup$LayoutParams;"))))
                            (setq total-weight (dex-add-float total-weight
                                                 (dex-iget lp "~LinearLayout$LayoutParams;" "weight" "F")))
                            (if (and
                                  (and (dex-if-nez main-exact) (dex-if-eqz (java-self "mainDim" this lp)))
                                  (dex-if-gtz (dex-cmpl-float
                                                (dex-iget lp "~LinearLayout$LayoutParams;" "weight" "F")
                                                (dex-int-to-float 0))))
                              (java-set-field "totalLength"
                                (dex-add-int (java-field "totalLength") (java-self "mainMargins" this lp)))
                              (progn
                                (java-self "measure" this c main-spec
                                  (if (dex-if-eqz (dex-cmpl-float total-weight (dex-int-to-float 0)))
                                    (java-field "totalLength")
                                    0) cross-spec)
                                (java-set-field "totalLength"
                                  (dex-add-int (java-field "totalLength")
                                    (dex-add-int (java-self "main" this c) (java-self "mainMargins" this lp))))
                                (setq state (dex-invoke-static "~View;" "combineMeasuredStates" "(II)I" state
                                              (dex-invoke-virtual c "~View;" "getMeasuredState" "()I")))))
                            (when (dex-if-eq (java-self "crossDim" this lp)
                                    (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))
                              (setq match-cross 1))
                            (setq max-cross (dex-invoke-static "~Math;" "max" "(II)I" max-cross
                                              (dex-add-int (java-self "cross" this c)
                                                (java-self "crossMargins" this lp))))))))
                    (java-set-field "totalLength"
                      (dex-add-int (java-field "totalLength") (java-self "mainPadding" this)))
                    (let ((min-main (if (dex-if-nez (java-self "vertical" this))
                                      (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")
                                      (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I"))))
                      (let ((main-size (dex-and-int
                                         (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I"
                                           (dex-invoke-static "~Math;" "max" "(II)I"
                                             (java-field "totalLength") min-main) main-spec 0)
                                         (dex-sget "~View;" "MEASURED_SIZE_MASK" "I"))))
                        (let ((delta (dex-sub-int main-size (java-field "totalLength"))))
                          (when (and
                                  (dex-if-gtz (dex-cmpl-float total-weight (dex-int-to-float 0)))
                                  (dex-if-nez delta))
                            (let ((sum (if (dex-if-gtz (dex-cmpl-float (java-field "weightSum")
                                                         (dex-int-to-float 0)))
                                         (java-field "weightSum")
                                         total-weight)))
                              (java-set-field "totalLength" 0)
                              (setq max-cross 0)
                              (let* ((i-2 0))
                                (java-loop ((dex-if-lt i-2 count) (setq i-2 (dex-add-int i-2 1)))
                                  (let ((c-2 (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i-2)))
                                    (when (dex-if-eq (dex-invoke-virtual c-2 "~View;" "getVisibility" "()I")
                                            (dex-sget "~View;" "GONE" "I"))
                                      (return-from continue))
                                    (let ((lp-2 (dex-check-cast "~LinearLayout$LayoutParams;"
                                                  (dex-invoke-virtual c-2 "~View;" "getLayoutParams"
                                                    "()~ViewGroup$LayoutParams;"))))
                                      (when (dex-if-gtz (dex-cmpl-float
                                                          (dex-iget lp-2 "~LinearLayout$LayoutParams;"
                                                            "weight" "F") (dex-int-to-float 0)))
                                        (let ((share (dex-float-to-int (dex-div-float
                                                                         (dex-mul-float
                                                                           (dex-iget lp-2
                                                                             "~LinearLayout$LayoutParams;"
                                                                             "weight" "F") (dex-int-to-float
                                                                                             delta)) sum))))
                                          (setq sum (dex-sub-float sum (dex-iget lp-2
                                                                         "~LinearLayout$LayoutParams;"
                                                                         "weight" "F")))
                                          (setq delta (dex-sub-int delta share))
                                          (let ((fresh (b2i (and
                                                              (dex-if-nez main-exact)
                                                              (dex-if-eqz (java-self "mainDim" this lp-2))))))
                                            (java-self "measureExact" this c-2
                                              (if (dex-if-nez fresh)
                                                share
                                                (dex-add-int (java-self "main" this c-2) share)) cross-spec)
                                            (setq state (dex-invoke-static "~View;" "combineMeasuredStates"
                                                          "(II)I" state (dex-invoke-virtual c-2 "~View;"
                                                                          "getMeasuredState" "()I"))))))
                                      (java-set-field "totalLength"
                                        (dex-add-int (java-field "totalLength")
                                          (dex-add-int (java-self "main" this c-2)
                                            (java-self "mainMargins" this lp-2))))
                                      (setq max-cross (dex-invoke-static "~Math;" "max" "(II)I" max-cross
                                                        (dex-add-int (java-self "cross" this c-2)
                                                          (java-self "crossMargins" this lp-2))))))))
                              (java-set-field "totalLength"
                                (dex-add-int (java-field "totalLength") (java-self "mainPadding" this)))))
                          (setq max-cross (dex-add-int max-cross (java-self "crossPadding" this)))
                          (let ((min-cross (if (dex-if-nez (java-self "vertical" this))
                                             (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")
                                             (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I"))))
                            (let ((cross-size (dex-and-int
                                                (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I"
                                                  (dex-invoke-static "~Math;" "max" "(II)I" max-cross
                                                    min-cross) cross-spec 0)
                                                (dex-sget "~View;" "MEASURED_SIZE_MASK" "I"))))
                              (if (dex-if-nez (java-self "vertical" this))
                                (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
                                  (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" cross-size
                                    cross-spec state) (dex-invoke-static "~View;" "resolveSizeAndState"
                                                        "(III)I" main-size main-spec
                                                        (dex-shl-int state (dex-sget "~View;"
                                                                             "MEASURED_HEIGHT_STATE_SHIFT" "I"))))
                                (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
                                  (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" main-size
                                    main-spec state) (dex-invoke-static "~View;" "resolveSizeAndState"
                                                       "(III)I" cross-size cross-spec
                                                       (dex-shl-int state (dex-sget "~View;"
                                                                            "MEASURED_HEIGHT_STATE_SHIFT" "I")))))
                              (when (and
                                      (dex-if-nez match-cross)
                                      (dex-if-ne
                                        (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" cross-spec)
                                        (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")))
                                (let ((exact (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                                               (if (dex-if-nez (java-self "vertical" this))
                                                 (dex-invoke-virtual this :self "getMeasuredWidth" "()I")
                                                 (dex-invoke-virtual this :self "getMeasuredHeight" "()I"))
                                               (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
                                  (let* ((i-3 0))
                                    (java-loop ((dex-if-lt i-3 count) (setq i-3 (dex-add-int i-3 1)))
                                      (let ((c-3 (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i-3)))
                                        (when (or
                                                (dex-if-eq
                                                  (dex-invoke-virtual c-3 "~View;" "getVisibility" "()I")
                                                  (dex-sget "~View;" "GONE" "I"))
                                                (dex-if-ne
                                                  (java-self "crossDim" this
                                                    (dex-check-cast "~LinearLayout$LayoutParams;"
                                                      (dex-invoke-virtual c-3 "~View;" "getLayoutParams"
                                                        "()~ViewGroup$LayoutParams;")))
                                                  (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")))
                                          (return-from continue))
                                        (java-self "measureExact" this c-3 (java-self "main" this c-3) exact))))))))))))))))))))
  (:method "onLayout" "(ZIIII)V" (changed l t% r b) (:protected)
    (let ((v (java-self "vertical" this)))
      (let ((abs-gravity (dex-invoke-static "~Gravity;" "getAbsoluteGravity" "(II)I" (java-field "gravity")
                           (dex-invoke-virtual this :self "getLayoutDirection" "()I"))))
        (let ((main-gravity (if (dex-if-nez v)
                              (dex-and-int (java-field "gravity")
                                (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I"))
                              (dex-and-int abs-gravity (dex-sget "~Gravity;" "HORIZONTAL_GRAVITY_MASK" "I")))))
          (let ((space (if (dex-if-nez v) (dex-sub-int b t%) (dex-sub-int r l))))
            (let ((pos (if (dex-if-nez v)
                         (dex-invoke-virtual this :self "getPaddingTop" "()I")
                         (dex-invoke-virtual this :self "getPaddingLeft" "()I"))))
              (if (dex-if-eq main-gravity (if (dex-if-nez v)
                                            (dex-sget "~Gravity;" "BOTTOM" "I")
                                            (dex-sget "~Gravity;" "RIGHT" "I")))
                (setq pos (dex-add-int pos (dex-sub-int space (java-field "totalLength"))))
                (when (dex-if-eq main-gravity (if (dex-if-nez v)
                                                (dex-sget "~Gravity;" "CENTER_VERTICAL" "I")
                                                (dex-sget "~Gravity;" "CENTER_HORIZONTAL" "I")))
                  (setq pos (dex-add-int pos (dex-div-int (dex-sub-int space (java-field "totalLength")) 2)))))
              (let ((cross-start (if (dex-if-nez v)
                                   (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                                   (dex-invoke-virtual this :self "getPaddingTop" "()I"))))
                (let ((cross-end (if (dex-if-nez v)
                                   (dex-sub-int (dex-sub-int r l)
                                     (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                                   (dex-sub-int (dex-sub-int b t%)
                                     (dex-invoke-virtual this :self "getPaddingBottom" "()I")))))
                  (let* ((i 0))
                    (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                                (setq i (dex-add-int i 1)))
                      (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
                        (when (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                                (dex-sget "~View;" "GONE" "I"))
                          (return-from continue))
                        (let ((lp (dex-check-cast "~LinearLayout$LayoutParams;"
                                    (dex-invoke-virtual c "~View;" "getLayoutParams"
                                      "()~ViewGroup$LayoutParams;"))))
                          (let ((w (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")))
                            (let ((h (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")))
                              (let ((g (if (dex-if-ltz (dex-iget lp "~LinearLayout$LayoutParams;" "gravity"
                                                         "I"))
                                         (java-field "gravity")
                                         (dex-iget lp "~LinearLayout$LayoutParams;" "gravity" "I"))))
                                (let ((x 0))
                                  (let ((y 0))
                                    (if (dex-if-nez v)
                                      (progn
                                        (block break-3
                                          (let ((%switch-4 (dex-and-int
                                                             (dex-invoke-static "~Gravity;"
                                                               "getAbsoluteGravity" "(II)I" g
                                                               (dex-invoke-virtual this
                                                                 :self "getLayoutDirection" "()I"))
                                                             (dex-sget "~Gravity;" "HORIZONTAL_GRAVITY_MASK"
                                                               "I"))))
                                            (tagbody
                                              (dex-sparse-switch %switch-4 ((1) case-5) ((5) case-6)
                                                (:default case-7))
                                              case-5
                                              (setq x (dex-sub-int
                                                        (dex-add-int
                                                          (dex-add-int cross-start (dex-div-int
                                                                                     (dex-sub-int
                                                                                       (dex-sub-int cross-end
                                                                                         cross-start) w) 2))
                                                          (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                            "leftMargin" "I")) (dex-iget lp
                                                                                 "~ViewGroup$MarginLayoutParams;"
                                                                                 "rightMargin" "I")))
                                              (return-from break-3)
                                              case-6
                                              (setq x (dex-sub-int (dex-sub-int cross-end w)
                                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                          "rightMargin" "I")))
                                              (return-from break-3)
                                              case-7
                                              (setq x (dex-add-int cross-start (dex-iget lp
                                                                                 "~ViewGroup$MarginLayoutParams;"
                                                                                 "leftMargin" "I")))
                                              (return-from break-3))))
                                        (setq y (dex-add-int pos (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                                   "topMargin" "I")))
                                        (setq pos (dex-add-int (dex-add-int y h)
                                                    (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                      "bottomMargin" "I"))))
                                      (progn
                                        (block break-8
                                          (let ((%switch-9 (dex-and-int g (dex-sget "~Gravity;"
                                                                            "VERTICAL_GRAVITY_MASK" "I"))))
                                            (tagbody
                                              (dex-sparse-switch %switch-9 ((16) case-10) ((80) case-11)
                                                (:default case-12))
                                              case-10
                                              (setq y (dex-sub-int
                                                        (dex-add-int
                                                          (dex-add-int cross-start (dex-div-int
                                                                                     (dex-sub-int
                                                                                       (dex-sub-int cross-end
                                                                                         cross-start) h) 2))
                                                          (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                            "topMargin" "I")) (dex-iget lp
                                                                                "~ViewGroup$MarginLayoutParams;"
                                                                                "bottomMargin" "I")))
                                              (return-from break-8)
                                              case-11
                                              (setq y (dex-sub-int (dex-sub-int cross-end h)
                                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                          "bottomMargin" "I")))
                                              (return-from break-8)
                                              case-12
                                              (setq y (dex-add-int cross-start (dex-iget lp
                                                                                 "~ViewGroup$MarginLayoutParams;"
                                                                                 "topMargin" "I")))
                                              (return-from break-8))))
                                        (setq x (dex-add-int pos (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                                   "leftMargin" "I")))
                                        (setq pos (dex-add-int (dex-add-int x w)
                                                    (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                      "rightMargin" "I")))))
                                    (dex-invoke-virtual c "~View;" "layout" "(IIII)V" x y (dex-add-int x w)
                                      (dex-add-int y h)))))))))))))))))))
  (:method "shouldDelayChildPressedState" "()Z" () (:public) (java-return 0))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "generateDefaultLayoutParams" "()~ViewGroup$LayoutParams;" "()~LinearLayout$LayoutParams;"
    (:protected :bridge :synthetic))
  (:bridge "generateLayoutParams" "(~AttributeSet;)~ViewGroup$LayoutParams;"
    "(~AttributeSet;)~LinearLayout$LayoutParams;"))
(java-class "~LinearLayout$LayoutParams;"
  (:super "~ViewGroup$MarginLayoutParams;" :access (:public :static) :source t :outer "~LinearLayout;")
  (:field "weight" "F" (:public))
  (:field "gravity" "I" (:public))
  (:method "<init>" "(~Context;~AttributeSet;)V" (c attrs) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~Context;~AttributeSet;)V" c attrs)
    (java-set-field "gravity" -1)
    (when (dex-if-nez attrs)
      (progn
        (java-set-field "weight" (dex-invoke-interface attrs "~AttributeSet;" "getAttributeFloatValue"
                                   "(~String;~String;F)F" (dex-sget-object "~LinearLayout;" "NS" "~String;")
                                   (dex-const-string "layout_weight") (dex-int-to-float 0)))
        (java-set-field "gravity"
          (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue" "(~String;~String;I)I"
            (dex-sget-object "~LinearLayout;" "NS" "~String;") (dex-const-string "layout_gravity") -1)))))
  (:method "<init>" "(II)V" (width height) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(II)V" width height)
    (java-set-field "gravity" -1))
  (:method "<init>" "(IIF)V" (width height weight) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(II)V" width height)
    (java-set-field "gravity" -1)
    (java-set-field "weight" weight))
  (:method "<init>" "(~ViewGroup$LayoutParams;)V" (p) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$LayoutParams;)V" p)
    (java-set-field "gravity" -1))
  (:method "<init>" "(~ViewGroup$MarginLayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$MarginLayoutParams;)V"
      source)
    (java-set-field "gravity" -1))
  (:method "<init>" "(~LinearLayout$LayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$MarginLayoutParams;)V"
      source)
    (java-set-field "gravity" -1)
    (java-set-field "weight" (dex-iget source :self "weight" "F"))
    (java-set-field "gravity" (dex-iget source :self "gravity" "I"))))
(java-class "~ListAdapter;"
  (:super "~Object;" :interfaces ("~Adapter;") :access (:public :abstract :interface) :source t)
  (:method "areAllItemsEnabled" "()Z" () (:public :abstract))
  (:method "isEnabled" "(I)Z" (position) (:public :abstract)))
(java-class "Landroid/widget/ListPopupWindow;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("POSITION_PROMPT_ABOVE" 0) ("POSITION_PROMPT_BELOW" 1) ("MATCH_PARENT" -1) ("WRAP_CONTENT" -2)
    ("INPUT_METHOD_FROM_FOCUSABLE" 0) ("INPUT_METHOD_NEEDED" 1) ("INPUT_METHOD_NOT_NEEDED" 2))
  (:field "popup" "~PopupWindow;" (:private :final))
  (:field "list" "~ListView;" (:private :final))
  (:field "adapter" "~ListAdapter;" (:private))
  (:fields "~View;" (:private) "anchor" "promptView")
  (:fields "I" (:private) "width" "height" "horizontalOffset" "verticalOffset" "promptPosition" "gravity"
    "selection")
  (:field "modal" "Z" (:private))
  (:field "itemClickListener" "~AdapterView$OnItemClickListener;" (:private))
  (:field "itemSelectedListener" "~AdapterView$OnItemSelectedListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" (java-sget "WRAP_CONTENT"))
    (java-set-field "height" (java-sget "WRAP_CONTENT"))
    (java-set-field "promptPosition" (java-sget "POSITION_PROMPT_ABOVE"))
    (java-set-field "selection" -1)
    (java-set-field "popup" (java-new "~PopupWindow;" "(~Context;~AttributeSet;II)V" context attrs
                              def-style-attr def-style-res))
    (java-set-field "list" (java-new "~ListView;" "(~Context;)V" context))
    (dex-invoke-virtual (java-field "list") "~ListView;" "setOnItemClickListener"
      "(~AdapterView$OnItemClickListener;)V"
      (dex-invoke-custom "~AdapterView$OnItemClickListener;" "onItemClick" "(~AdapterView;~View;IJ)V"
        (:invoke-direct :self "lambda$new$0" "(~AdapterView;~View;IJ)V") this))
    (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "setContentView" "(~View;)V" (java-field "list")))
  (:method "setAdapter" "(~ListAdapter;)V" (adapter) (:public)
    (java-set-field "adapter" adapter)
    (dex-invoke-virtual (java-field "list") "~ListView;" "setAdapter" "(~ListAdapter;)V" adapter))
  (:set "setPromptPosition" "promptPosition" position)
  (:get "getPromptPosition" "promptPosition")
  (:set "setPromptView" "promptView" prompt)
  (:method "setModal" "(Z)V" (modal) (:public)
    (java-set-field "modal" modal)
    (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "setFocusable" "(Z)V" modal))
  (:get "isModal" "modal")
  (:delegate "setSoftInputMode" "(I)V" (mode) "popup")
  (:delegate "getSoftInputMode" "()I" () "popup")
  (:method "setListSelector" "(~Drawable;)V" (selector) (:public))
  (:delegate "getBackground" "()~Drawable;" () "popup")
  (:delegate "setBackgroundDrawable" "(~Drawable;)V" (d) "popup")
  (:delegate "setAnimationStyle" "(I)V" (animation-style) "popup")
  (:delegate "getAnimationStyle" "()I" () "popup")
  (:get "getAnchorView" "anchor")
  (:set "setAnchorView" "anchor" anchor)
  (:get "getHorizontalOffset" "horizontalOffset")
  (:set "setHorizontalOffset" "horizontalOffset" offset)
  (:get "getVerticalOffset" "verticalOffset")
  (:set "setVerticalOffset" "verticalOffset" offset)
  (:set "setDropDownGravity" "gravity" gravity)
  (:get "getWidth" "width")
  (:set "setWidth" "width" width)
  (:method "setContentWidth" "(I)V" (width) (:public)
    (let ((bg (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "getBackground" "()~Drawable;")))
      (when (dex-if-eqz bg) (progn (java-set-field "width" width) (java-return)))
      (let ((pad (java-new "~Rect;" "()V")))
        (dex-invoke-virtual bg "~Drawable;" "getPadding" "(~Rect;)Z" pad)
        (java-set-field "width" (dex-add-int
                                  (dex-add-int (dex-iget pad "~Rect;" "left" "I")
                                    (dex-iget pad "~Rect;" "right" "I")) width)))))
  (:get "getHeight" "height")
  (:method "setHeight" "(I)V" (height) (:public)
    (when (and
            (and (dex-if-ltz height) (dex-if-ne height (java-sget "WRAP_CONTENT")))
            (dex-if-ne height (java-sget "MATCH_PARENT")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string
                     "Invalid height. Must be a positive value, MATCH_PARENT, or WRAP_CONTENT."))))
    (java-set-field "height" height))
  (:set "setOnItemClickListener" "itemClickListener" l)
  (:set "setOnItemSelectedListener" "itemSelectedListener" l)
  (:method "show" "()V" () (:public)
    (when (dex-if-eqz (java-field "anchor")) (java-return))
    (let ((w (if (dex-if-eq (java-field "width") (java-sget "WRAP_CONTENT"))
               (dex-invoke-virtual (java-field "anchor") "~View;" "getWidth" "()I")
               (java-field "width"))))
      (let ((h (java-field "height")))
        (when (dex-if-eq (java-field "height") (java-sget "WRAP_CONTENT"))
          (let ((most (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "getMaxAvailableHeight"
                        "(~View;I)I" (java-field "anchor") (java-field "verticalOffset"))))
            (let ((across (if (dex-if-gtz w)
                            (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" w
                              (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                            (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                              (dex-iget (dex-invoke-static "~Device;" "metrics" "()~DisplayMetrics;")
                                "~DisplayMetrics;" "widthPixels" "I")
                              (dex-sget "~View$MeasureSpec;" "AT_MOST" "I")))))
              (dex-invoke-virtual (java-field "list") "~ListView;" "measure" "(II)V" across
                (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                  (dex-invoke-static "~Math;" "max" "(II)I" most 0)
                  (dex-sget "~View$MeasureSpec;" "AT_MOST" "I")))
              (setq h (dex-invoke-virtual (java-field "list") "~ListView;" "getMeasuredHeight" "()I")))))
        (when (dex-if-nez (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "isShowing" "()Z"))
          (progn
            (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "update" "(~View;IIII)V"
              (java-field "anchor") (java-field "horizontalOffset") (java-field "verticalOffset") w h)
            (java-return)))
        (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "setWidth" "(I)V" w)
        (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "setHeight" "(I)V" h)
        (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "showAsDropDown" "(~View;III)V"
          (java-field "anchor") (java-field "horizontalOffset") (java-field "verticalOffset")
          (java-field "gravity"))
        (when (dex-if-gez (java-field "selection"))
          (dex-invoke-virtual (java-field "list") "~ListView;" "setSelection" "(I)V" (java-field "selection"))))))
  (:delegate "dismiss" "()V" () "popup")
  (:delegate "setOnDismissListener" "(~PopupWindow$OnDismissListener;)V" (listener) "popup")
  (:delegate "setInputMethodMode" "(I)V" (mode) "popup")
  (:delegate "getInputMethodMode" "()I" () "popup")
  (:method "setSelection" "(I)V" (position) (:public)
    (java-set-field "selection" position)
    (when (dex-if-nez (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "isShowing" "()Z"))
      (dex-invoke-virtual (java-field "list") "~ListView;" "setSelection" "(I)V" position)))
  (:method "clearListSelection" "()V" () (:public) (java-set-field "selection" -1))
  (:delegate "isShowing" "()Z" () "popup")
  (:method "isInputMethodNotNeeded" "()Z" () (:public)
    (java-return (b2i (dex-if-eq
                        (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "getInputMethodMode" "()I")
                        (java-sget "INPUT_METHOD_NOT_NEEDED")))))
  (:method "performItemClick" "(I)Z" (position) (:public)
    (when (or
            (or (not (dex-if-nez (java-self "isShowing" this))) (dex-if-eqz (java-field "itemClickListener")))
            (dex-if-eqz (java-field "adapter")))
      (java-return 0))
    (dex-invoke-interface (java-field "itemClickListener") "~AdapterView$OnItemClickListener;" "onItemClick"
      "(~AdapterView;~View;IJ)V" (java-field "list") 0 position
      (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItemId" "(I)J" position))
    (java-return 1))
  (:method "getSelectedItem" "()~Object;" () (:public)
    (java-return (if (and
                       (and (dex-if-nez (java-self "isShowing" this)) (dex-if-nez (java-field "adapter")))
                       (dex-if-gez (java-field "selection")))
                   (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItem" "(I)~Object;"
                     (java-field "selection"))
                   0)))
  (:method "getSelectedItemPosition" "()I" () (:public)
    (java-return (if (dex-if-nez (java-self "isShowing" this)) (java-field "selection") -1)))
  (:method "getSelectedItemId" "()J" () (:public)
    (java-return (if (and
                       (and (dex-if-nez (java-self "isShowing" this)) (dex-if-nez (java-field "adapter")))
                       (dex-if-gez (java-field "selection")))
                   (dex-invoke-interface (java-field "adapter") "~ListAdapter;" "getItemId" "(I)J"
                     (java-field "selection"))
                   (dex-sget-wide "~Long;" "MIN_VALUE" "J"))))
  (:method "getSelectedView" "()~View;" () (:public) (java-return 0))
  (:method "getListView" "()~ListView;" () (:public)
    (java-return (if (dex-if-nez (dex-invoke-virtual (java-field "popup") "~PopupWindow;" "isShowing" "()Z"))
                   (java-field "list")
                   0)))
  (:method "createDragToOpenListener" "(~View;)~View$OnTouchListener;" (src) (:public)
    (java-return (dex-invoke-custom "~View$OnTouchListener;" "onTouch" "(~View;~MotionEvent;)Z"
                   (:invoke-static :self "lambda$createDragToOpenListener$1" "(~View;~MotionEvent;)Z"))))
  (:method "lambda$new$0" "(~AdapterView;~View;IJ)V" (parent view position id) (:private :synthetic)
    (when (dex-if-nez (java-field "itemClickListener"))
      (dex-invoke-interface (java-field "itemClickListener") "~AdapterView$OnItemClickListener;" "onItemClick"
        "(~AdapterView;~View;IJ)V" parent view position id)))
  (:method "lambda$createDragToOpenListener$1" "(~View;~MotionEvent;)Z" (v event)
      (:private :static :synthetic)
    (java-return 0)))
(java-class "~ListView;"
  (:super "~AbsListView;" :access (:public) :source t)
  (:fields "~ArrayList;" (:private :final) "headers" "footers")
  (:field "userAdapter" "~ListAdapter;" (:private))
  (:field "divider" "~Drawable;" (:private))
  (:field "dividerHeight" "I" (:private))
  (:fields "Z" (:private) "headerDividers" "footerDividers" "itemsCanFocus")
  (:field "firstTop" "I" (:private))
  (:field "scrap" "~SparseArray;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~AbsListView;" "<init>" "(~Context;)V" context)
    (java-set-field "headers" (java-new "~ArrayList;" "()V"))
    (java-set-field "footers" (java-new "~ArrayList;" "()V"))
    (java-set-field "headerDividers" 1)
    (java-set-field "footerDividers" 1)
    (java-set-field "scrap" (java-new "~SparseArray;" "()V")))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~AbsListView;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "headers" (java-new "~ArrayList;" "()V"))
    (java-set-field "footers" (java-new "~ArrayList;" "()V"))
    (java-set-field "headerDividers" 1)
    (java-set-field "footerDividers" 1)
    (java-set-field "scrap" (java-new "~SparseArray;" "()V")))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~AbsListView;" "<init>" "(~Context;~AttributeSet;I)V" context attrs
      def-style-attr)
    (java-set-field "headers" (java-new "~ArrayList;" "()V"))
    (java-set-field "footers" (java-new "~ArrayList;" "()V"))
    (java-set-field "headerDividers" 1)
    (java-set-field "footerDividers" 1)
    (java-set-field "scrap" (java-new "~SparseArray;" "()V")))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~AbsListView;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "headers" (java-new "~ArrayList;" "()V"))
    (java-set-field "footers" (java-new "~ArrayList;" "()V"))
    (java-set-field "headerDividers" 1)
    (java-set-field "footerDividers" 1)
    (java-set-field "scrap" (java-new "~SparseArray;" "()V")))
  (:method "addHeaderView" "(~View;~Object;Z)V" (v data is-selectable) (:public)
    (dex-invoke-virtual (java-field "headers") "~ArrayList;" "add" "(~Object;)Z"
      (java-self "info" this v data is-selectable))
    (java-self "wrap" this))
  (:method "addHeaderView" "(~View;)V" (v) (:public)
    (dex-invoke-virtual this :self "addHeaderView" "(~View;~Object;Z)V" v 0 1))
  (:method "getHeaderViewsCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "headers") "~ArrayList;" "size" "()I")))
  (:method "removeHeaderView" "(~View;)Z" (v) (:public)
    (java-return (java-self "remove" this (java-field "headers") v)))
  (:method "addFooterView" "(~View;~Object;Z)V" (v data is-selectable) (:public)
    (dex-invoke-virtual (java-field "footers") "~ArrayList;" "add" "(~Object;)Z"
      (java-self "info" this v data is-selectable))
    (java-self "wrap" this))
  (:method "addFooterView" "(~View;)V" (v) (:public)
    (dex-invoke-virtual this :self "addFooterView" "(~View;~Object;Z)V" v 0 1))
  (:method "getFooterViewsCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "footers") "~ArrayList;" "size" "()I")))
  (:method "removeFooterView" "(~View;)Z" (v) (:public)
    (java-return (java-self "remove" this (java-field "footers") v)))
  (:method "info" "(~View;~Object;Z)~ListView$FixedViewInfo;" (v data selectable) (:private)
    (let ((i (java-new "~ListView$FixedViewInfo;" "(~ListView;)V" this)))
      (dex-iput-object i "~ListView$FixedViewInfo;" "view" "~View;" v)
      (dex-iput-object i "~ListView$FixedViewInfo;" "data" "~Object;" data)
      (dex-iput-boolean i "~ListView$FixedViewInfo;" "isSelectable" "Z" selectable)
      (java-return i)))
  (:method "remove" "(~ArrayList;~View;)Z" (list v) (:private)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual list "~ArrayList;" "size" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-eq
                (dex-iget-object
                  (dex-check-cast "~ListView$FixedViewInfo;"
                    (dex-invoke-virtual list "~ArrayList;" "get" "(I)~Object;" i)) "~ListView$FixedViewInfo;"
                  "view" "~View;") v)
          (progn
            (dex-check-cast "~ListView$FixedViewInfo;"
              (dex-invoke-virtual list "~ArrayList;" "remove" "(I)~Object;" i))
            (java-self "wrap" this)
            (java-return 1)))))
    (java-return 0))
  (:method "wrap" "()V" () (:private)
    (when (dex-if-eqz (java-field "userAdapter")) (java-return))
    (let ((a (if (and
                   (dex-if-nez (dex-invoke-virtual (java-field "headers") "~ArrayList;" "isEmpty" "()Z"))
                   (dex-if-nez (dex-invoke-virtual (java-field "footers") "~ArrayList;" "isEmpty" "()Z")))
               (java-field "userAdapter")
               (java-new "~HeaderViewListAdapter;" "(~ArrayList;~ArrayList;~ListAdapter;)V"
                 (java-field "headers") (java-field "footers") (java-field "userAdapter")))))
      (if (dex-if-ne a (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;"))
        (dex-invoke-super this "~AbsListView;" "setAdapter" "(~ListAdapter;)V" a)
        (progn
          (dex-invoke-virtual this :self "requestLayout" "()V")
          (dex-invoke-virtual this :self "invalidate" "()V")))))
  (:method "getAdapter" "()~ListAdapter;" () (:public)
    (java-return (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;")))
  (:method "setAdapter" "(~ListAdapter;)V" (adapter) (:public)
    (java-set-field "userAdapter" adapter)
    (dex-invoke-virtual (java-field "scrap") "~SparseArray;" "clear" "()V")
    (java-set-field "firstTop" 0)
    (dex-invoke-super this "~AbsListView;" "setAdapter" "(~ListAdapter;)V"
      (if (or
            (dex-if-eqz adapter)
            (and
              (dex-if-nez (dex-invoke-virtual (java-field "headers") "~ArrayList;" "isEmpty" "()Z"))
              (dex-if-nez (dex-invoke-virtual (java-field "footers") "~ArrayList;" "isEmpty" "()Z"))))
        adapter
        (java-new "~HeaderViewListAdapter;" "(~ArrayList;~ArrayList;~ListAdapter;)V" (java-field "headers")
          (java-field "footers") adapter))))
  (:method "setSelection" "(I)V" (position) (:public)
    (when (or
            (or
              (dex-if-eqz (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;"))
              (dex-if-ltz position))
            (dex-if-ge position (dex-invoke-interface
                                  (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;")
                                  "~ListAdapter;" "getCount" "()I")))
      (java-return))
    (dex-iput this "~AdapterView;" "firstPosition" "I" position)
    (java-set-field "firstTop" 0)
    (dex-iput this "~AdapterView;" "selectedPosition" "I" position)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V")
    (dex-invoke-virtual this :self "fireSelected" "()V"))
  (:method "setDivider" "(~Drawable;)V" (divider) (:public)
    (java-set-field "divider" divider)
    (when (and
            (dex-if-nez divider)
            (dex-if-gtz (dex-invoke-virtual divider "~Drawable;" "getIntrinsicHeight" "()I")))
      (java-set-field "dividerHeight" (dex-invoke-virtual divider "~Drawable;" "getIntrinsicHeight" "()I")))
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getDivider" "divider")
  (:method "setDividerHeight" "(I)V" (height) (:public)
    (java-set-field "dividerHeight" height)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getDividerHeight" "dividerHeight")
  (:set "setHeaderDividersEnabled" "headerDividers" enabled)
  (:get "areHeaderDividersEnabled" "headerDividers")
  (:set "setFooterDividersEnabled" "footerDividers" enabled)
  (:get "areFooterDividersEnabled" "footerDividers")
  (:set "setItemsCanFocus" "itemsCanFocus" items-can-focus)
  (:get "getItemsCanFocus" "itemsCanFocus")
  (:method "obtain" "(I)~View;" (position) (:private)
    :form
    (let ((l 0))
      (block method
        (let ((type (dex-invoke-interface (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;")
                      "~ListAdapter;" "getItemViewType" "(I)I" position)))
          (let ((q (if (dex-if-gez type)
                     (dex-check-cast "~ArrayDeque;"
                       (dex-invoke-virtual (java-field "scrap") "~SparseArray;" "get" "(I)~Object;" type))
                     0)))
            (let ((v (dex-invoke-interface (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;")
                       "~ListAdapter;" "getView" "(I~View;~ViewGroup;)~View;" position
                       (if (dex-if-nez q)
                         (dex-check-cast "~View;" (dex-invoke-virtual q "~ArrayDeque;" "poll" "()~Object;"))
                         0) this)))
              (let ((p (dex-invoke-virtual v "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;")))
                (let ((lp (if (dex-if-eqz p)
                            (dex-check-cast "~AbsListView$LayoutParams;"
                              (dex-invoke-virtual this :self "generateDefaultLayoutParams"
                                "()~ViewGroup$LayoutParams;"))
                            (if (java-instance l "~AbsListView$LayoutParams;" p)
                              l
                              (java-new "~AbsListView$LayoutParams;" "(~ViewGroup$LayoutParams;)V" p)))))
                  (dex-iput lp "~AbsListView$LayoutParams;" "viewType" "I" type)
                  (dex-invoke-virtual v "~View;" "setLayoutParams" "(~ViewGroup$LayoutParams;)V" lp)
                  (java-return v)))))))))
  (:method "recycle" "(~View;)V" (v) (:private)
    (let ((type (dex-iget
                  (dex-check-cast "~AbsListView$LayoutParams;"
                    (dex-invoke-virtual v "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))
                  "~AbsListView$LayoutParams;" "viewType" "I")))
      (when (dex-if-ltz type) (java-return))
      (let ((q (dex-check-cast "~ArrayDeque;"
                 (dex-invoke-virtual (java-field "scrap") "~SparseArray;" "get" "(I)~Object;" type))))
        (when (dex-if-eqz q)
          (dex-invoke-virtual (java-field "scrap") "~SparseArray;" "put" "(I~Object;)V" type
            (setq q (java-new "~ArrayDeque;" "()V"))))
        (dex-invoke-virtual q "~ArrayDeque;" "add" "(~Object;)Z" v))))
  (:method "measureItem" "(~View;I)V" (v width-spec) (:private)
    (let ((lp (dex-invoke-virtual v "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;")))
      (let ((ws (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I" width-spec
                  (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                    (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                  (dex-iget lp "~ViewGroup$LayoutParams;" "width" "I"))))
        (let ((hs (if (dex-if-gtz (dex-iget lp "~ViewGroup$LayoutParams;" "height" "I"))
                    (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                      (dex-iget lp "~ViewGroup$LayoutParams;" "height" "I")
                      (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                    (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" 0
                      (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")))))
          (dex-invoke-virtual v "~View;" "measure" "(II)V" ws hs)))))
  (:method "itemHeight" "(I)I" (position) (:private)
    (let ((v (java-self "obtain" this position)))
      (java-self "measureItem" this v
        (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
          (dex-invoke-virtual this :self "getWidth" "()I") (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")))
      (let ((h (dex-invoke-virtual v "~View;" "getMeasuredHeight" "()I")))
        (java-self "recycle" this v)
        (java-return h))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((count (if (dex-if-nez (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;"))
                   (dex-invoke-interface (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;")
                     "~ListAdapter;" "getCount" "()I")
                   0)))
      (let ((wmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" width-measure-spec)))
        (let ((hmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" height-measure-spec)))
          (let ((width (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" width-measure-spec)))
            (let ((height (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" height-measure-spec)))
              (let ((child-width 0))
                (let ((total (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                               (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
                  (when (and
                          (dex-if-gtz count)
                          (or
                            (dex-if-eq wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                            (dex-if-ne hmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
                    (let ((limit (if (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))
                                   height
                                   (dex-sget "~Integer;" "MAX_VALUE" "I"))))
                      (let* ((i 0))
                        (java-loop ((and (dex-if-lt i count) (dex-if-lt total limit))
                                    (setq i (dex-add-int i 1)))
                          (let ((v (java-self "obtain" this i)))
                            (java-self "measureItem" this v
                              (if (dex-if-eq wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                                width-measure-spec
                                (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" width
                                  (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
                            (setq child-width (dex-invoke-static "~Math;" "max" "(II)I" child-width
                                                (dex-invoke-virtual v "~View;" "getMeasuredWidth" "()I")))
                            (setq total (dex-add-int total (dex-add-int
                                                             (dex-invoke-virtual v "~View;"
                                                               "getMeasuredHeight" "()I")
                                                             (if (dex-if-gtz i)
                                                               (java-field "dividerHeight")
                                                               0))))
                            (java-self "recycle" this v)
                            (when (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                              (return-from break)))))))
                  (when (dex-if-eq wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                    (setq width (dex-add-int
                                  (dex-add-int child-width (dex-invoke-virtual this :self "getPaddingLeft"
                                                             "()I"))
                                  (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
                  (if (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))
                    (setq height (dex-invoke-static "~Math;" "min" "(II)I" total height))
                    (when (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                      (setq height total)))
                  (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
                    (dex-invoke-static "~Math;" "max" "(II)I" width
                      (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I"))
                    (dex-invoke-static "~Math;" "max" "(II)I" height
                      (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))))))))))
  (:method "onLayout" "(ZIIII)V" (changed l t% r b) (:protected) (java-self "layoutChildren" this))
  (:method "layoutChildren" "()V" () (:protected)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                  (setq i (dex-add-int i 1)))
        (java-self "recycle" this (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i))))
    (dex-invoke-virtual this :self "removeAllViewsInLayout" "()V")
    (let ((count (if (dex-if-nez (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;"))
                   (dex-invoke-interface (dex-iget-object this "~AbsListView;" "mAdapter" "~ListAdapter;")
                     "~ListAdapter;" "getCount" "()I")
                   0)))
      (when (dex-if-eqz count)
        (progn
          (dex-iput this "~AdapterView;" "firstPosition" "I" 0)
          (java-set-field "firstTop" 0)
          (dex-invoke-virtual this :self "reportScroll" "()V")
          (java-return)))
      (let ((top (dex-invoke-virtual this :self "getPaddingTop" "()I")))
        (let ((bottom (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
                        (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
          (dex-iput this "~AdapterView;" "firstPosition" "I"
            (dex-invoke-static "~Math;" "max" "(II)I" 0
              (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget this "~AdapterView;" "firstPosition" "I")
                (dex-sub-int count 1))))
          (java-loop ((and
                        (dex-if-gtz (java-field "firstTop"))
                        (dex-if-gtz (dex-iget this "~AdapterView;" "firstPosition" "I"))))
            (java-set-field "firstTop"
              (dex-sub-int (java-field "firstTop")
                (dex-add-int
                  (java-self "itemHeight" this
                    (let* ((%old-6 (dex-iget this "~AdapterView;" "firstPosition" "I"))
                           (%new-7 (dex-sub-int %old-6 1)))
                      (dex-iput this "~AdapterView;" "firstPosition" "I" %new-7)
                      %new-7)) (java-field "dividerHeight")))))
          (java-loop ((dex-if-lt (dex-iget this "~AdapterView;" "firstPosition" "I") (dex-sub-int count 1)))
            (let ((h (dex-add-int
                       (java-self "itemHeight" this (dex-iget this "~AdapterView;" "firstPosition" "I"))
                       (java-field "dividerHeight"))))
              (when (dex-if-gtz (dex-add-int (java-field "firstTop") h)) (return-from break))
              (java-set-field "firstTop" (dex-add-int (java-field "firstTop") h))
              (dex-iput this "~AdapterView;" "firstPosition" "I"
                (dex-add-int (dex-iget this "~AdapterView;" "firstPosition" "I") 1))))
          (when (and
                  (dex-if-eqz (dex-iget this "~AdapterView;" "firstPosition" "I"))
                  (dex-if-gtz (java-field "firstTop")))
            (java-set-field "firstTop" 0))
          (let ((width-spec (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                              (dex-invoke-virtual this :self "getWidth" "()I")
                              (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
            (let ((y (dex-add-int top (java-field "firstTop"))))
              (let ((pos (dex-iget this "~AdapterView;" "firstPosition" "I")))
                (java-loop ((and (dex-if-lt pos count) (dex-if-lt y bottom)) (setq pos (dex-add-int pos 1)))
                  (let ((v (java-self "obtain" this pos)))
                    (java-self "measureItem" this v width-spec)
                    (java-self "place" this v -1 y)
                    (setq y (dex-add-int y (dex-add-int
                                             (dex-invoke-virtual v "~View;" "getMeasuredHeight" "()I")
                                             (java-field "dividerHeight"))))))
                (let ((gap (dex-sub-int bottom (dex-sub-int y (java-field "dividerHeight")))))
                  (when (and
                          (and (dex-if-eq pos count) (dex-if-gtz gap))
                          (or
                            (dex-if-gtz (dex-iget this "~AdapterView;" "firstPosition" "I"))
                            (dex-if-ltz (java-field "firstTop"))))
                    (progn
                      (let* ((i-2 0))
                        (java-loop ((dex-if-lt i-2 (dex-invoke-virtual this :self "getChildCount" "()I"))
                                    (setq i-2 (dex-add-int i-2 1)))
                          (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i-2)
                            "~View;" "offsetTopAndBottom" "(I)V" gap)))
                      (java-loop ((and
                                    (dex-if-gt
                                      (dex-invoke-virtual
                                        (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0) "~View;"
                                        "getTop" "()I") top)
                                    (dex-if-gtz (dex-iget this "~AdapterView;" "firstPosition" "I"))))
                        (let ((v-2 (java-self "obtain" this (let* ((%old-19 (dex-iget this "~AdapterView;"
                                                                              "firstPosition" "I"))
                                                                   (%new-20 (dex-sub-int %old-19 1)))
                                                              (dex-iput this "~AdapterView;" "firstPosition"
                                                                "I" %new-20)
                                                              %new-20))))
                          (java-self "measureItem" this v-2 width-spec)
                          (java-self "place" this v-2 0
                            (dex-sub-int
                              (dex-sub-int
                                (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)
                                  "~View;" "getTop" "()I") (java-field "dividerHeight"))
                              (dex-invoke-virtual v-2 "~View;" "getMeasuredHeight" "()I")))))
                      (let ((over (dex-sub-int
                                    (dex-invoke-virtual
                                      (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0) "~View;"
                                      "getTop" "()I") top)))
                        (when (and
                                (dex-if-eqz (dex-iget this "~AdapterView;" "firstPosition" "I"))
                                (dex-if-gtz over))
                          (let* ((i-3 0))
                            (java-loop ((dex-if-lt i-3 (dex-invoke-virtual this :self "getChildCount" "()I"))
                                        (setq i-3 (dex-add-int i-3 1)))
                              (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i-3)
                                "~View;" "offsetTopAndBottom" "(I)V" (dex-neg-int over))))))))
                  (java-set-field "firstTop"
                    (dex-sub-int
                      (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0) "~View;"
                        "getTop" "()I") top))
                  (dex-invoke-virtual this :self "refreshChecked" "()V")
                  (dex-invoke-virtual this :self "reportScroll" "()V")))))))))
  (:method "place" "(~View;II)V" (v index y) (:private)
    (dex-invoke-virtual this :self "addViewInLayout" "(~View;I~ViewGroup$LayoutParams;Z)Z" v index
      (dex-invoke-virtual v "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;") 1)
    (let ((x (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
      (dex-invoke-virtual v "~View;" "layout" "(IIII)V" x y
        (dex-add-int x (dex-invoke-virtual v "~View;" "getMeasuredWidth" "()I"))
        (dex-add-int y (dex-invoke-virtual v "~View;" "getMeasuredHeight" "()I")))))
  (:method "scrollContentBy" "(I)V" (dy) ()
    (when (or (dex-if-eqz dy) (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I")))
      (java-return))
    (java-set-field "firstTop" (dex-sub-int (java-field "firstTop") dy))
    (java-self "layoutChildren" this)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "dispatchDraw" "(~Canvas;)V" (canvas) (:protected)
    (dex-invoke-super this "~AbsListView;" "dispatchDraw" "(~Canvas;)V" canvas)
    (when (or (dex-if-eqz (java-field "divider")) (dex-if-lez (java-field "dividerHeight"))) (java-return))
    (let* ((i 0))
      (java-loop ((dex-if-lt (dex-add-int i 1) (dex-invoke-virtual this :self "getChildCount" "()I"))
                  (setq i (dex-add-int i 1)))
        (let ((y (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i) "~View;"
                   "getBottom" "()I")))
          (dex-invoke-virtual (java-field "divider") "~Drawable;" "setBounds" "(IIII)V"
            (dex-invoke-virtual this :self "getPaddingLeft" "()I") y
            (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
              (dex-invoke-virtual this :self "getPaddingRight" "()I"))
            (dex-add-int y (java-field "dividerHeight")))
          (dex-invoke-virtual (java-field "divider") "~Drawable;" "draw" "(~Canvas;)V" canvas)))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "getAdapter" "()~Adapter;" "()~ListAdapter;")
  (:bridge "setAdapter" "(~Adapter;)V" "(~ListAdapter;)V"))
(java-class "~ListView$FixedViewInfo;"
  (:super "~Object;" :access (:public) :source t :outer "~ListView;")
  (:field "this$0" "~ListView;" (:final :synthetic))
  (:field "view" "~View;" (:public))
  (:field "data" "~Object;" (:public))
  (:field "isSelectable" "Z" (:public))
  (:method "<init>" "(~ListView;)V" (%outer) (:public :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")))
(java-class "~Magnifier;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("SOURCE_BOUND_MAX_IN_SURFACE" 0) ("SOURCE_BOUND_MAX_VISIBLE" 1))
  (:fields "I" (:private :final) "width" "height")
  (:method "<init>" "(~View;)V" (view) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" 100)
    (java-set-field "height" 48))
  (:method "show" "(FF)V" (source-center-x source-center-y) (:public))
  (:method "show" "(FFFF)V" (source-center-x source-center-y magnifier-center-x magnifier-center-y) (:public))
  (:method "dismiss" "()V" () (:public))
  (:method "update" "()V" () (:public))
  (:get "getWidth" "width")
  (:get "getHeight" "height")
  (:get "getSourceWidth" "width")
  (:get "getSourceHeight" "height")
  (:method "getZoom" "()F" () (:public) (java-return (dex-const-float #x3FA00000)))
  (:method "setZoom" "(F)V" (zoom) (:public))
  (:method "getPosition" "()~Point;" () (:public) (java-return 0))
  (:method "getSourcePosition" "()~Point;" () (:public) (java-return 0)))
(java-class "~Magnifier$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~Magnifier;")
  (:field "view" "~View;" (:private :final))
  (:method "<init>" "(~View;)V" (view) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "view" view))
  (:method "setSize" "(II)~Magnifier$Builder;" (width height) (:public) (java-return this))
  (:method "setInitialZoom" "(F)~Magnifier$Builder;" (zoom) (:public) (java-return this))
  (:method "setElevation" "(F)~Magnifier$Builder;" (elevation) (:public) (java-return this))
  (:method "setCornerRadius" "(F)~Magnifier$Builder;" (corner-radius) (:public) (java-return this))
  (:method "setClippingEnabled" "(Z)~Magnifier$Builder;" (clip) (:public) (java-return this))
  (:method "setDefaultSourceToMagnifierOffset" "(II)~Magnifier$Builder;" (horizontal-offset vertical-offset)
      (:public)
    (java-return this))
  (:method "setOverlay" "(~Drawable;)~Magnifier$Builder;" (overlay) (:public) (java-return this))
  (:method "setSourceBounds" "(IIII)~Magnifier$Builder;" (left top right bottom) (:public) (java-return this))
  (:method "build" "()~Magnifier;" () (:public)
    (java-return (java-new "~Magnifier;" "(~View;)V" (java-field "view")))))
(java-class "~MediaController;"
  (:super "~FrameLayout;" :access (:public) :source t)
  (:field "DEFAULT_TIMEOUT" "I" (:private :static :final) 3000)
  (:field "player" "~MediaController$MediaPlayerControl;" (:private))
  (:field "showing" "Z" (:private))
  (:field "hide" "~Runnable;" (:private :final))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "hide" (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-virtual :self "hide" "()V")
                             this)))
  (:method "<init>" "(~Context;Z)V" (context use-fast-forward) (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;)V" context)
    (java-set-field "hide" (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-virtual :self "hide" "()V")
                             this)))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;Z)V" context 1))
  (:set "setMediaPlayer" "player" player)
  (:method "setAnchorView" "(~View;)V" (view) (:public))
  (:method "show" "()V" () (:public)
    (dex-invoke-virtual this :self "show" "(I)V" (java-sget "DEFAULT_TIMEOUT")))
  (:method "show" "(I)V" (timeout) (:public)
    (java-set-field "showing" 1)
    (dex-invoke-virtual this :self "removeCallbacks" "(~Runnable;)Z" (java-field "hide"))
    (when (dex-if-nez timeout)
      (dex-invoke-virtual this :self "postDelayed" "(~Runnable;J)Z" (java-field "hide")
        (dex-int-to-long timeout))))
  (:get "isShowing" "showing")
  (:method "hide" "()V" () (:public)
    (dex-invoke-virtual this :self "removeCallbacks" "(~Runnable;)Z" (java-field "hide"))
    (java-set-field "showing" 0))
  (:method "setPrevNextListeners" "(~View$OnClickListener;~View$OnClickListener;)V" (next prev) (:public))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (event) (:public)
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual event "~MotionEvent;" "getActionMasked" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((3) case-5) (:default case-6))
          case-3
          (dex-invoke-virtual this :self "show" "(I)V" 0)
          (return-from break-1)
          case-4
          (dex-invoke-virtual this :self "show" "(I)V" (java-sget "DEFAULT_TIMEOUT"))
          (return-from break-1)
          case-5
          (java-self "hide" this)
          (return-from break-1)
          case-6
          (return-from break-1))))
    (java-return 1))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~MediaController$MediaPlayerControl;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaController;")
  (:method "start" "()V" () (:public :abstract))
  (:method "pause" "()V" () (:public :abstract))
  (:method "getDuration" "()I" () (:public :abstract))
  (:method "getCurrentPosition" "()I" () (:public :abstract))
  (:method "seekTo" "(I)V" (pos) (:public :abstract))
  (:method "isPlaying" "()Z" () (:public :abstract))
  (:method "getBufferPercentage" "()I" () (:public :abstract))
  (:method "canPause" "()Z" () (:public :abstract))
  (:method "canSeekBackward" "()Z" () (:public :abstract))
  (:method "canSeekForward" "()Z" () (:public :abstract))
  (:method "getAudioSessionId" "()I" () (:public :abstract)))
(java-class "~MultiAutoCompleteTextView;"
  (:super "~AutoCompleteTextView;" :access (:public) :source t)
  (:field "tokenizer" "~MultiAutoCompleteTextView$Tokenizer;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:set "setTokenizer" "tokenizer" t%)
  (:method "cursor" "()I" () (:private)
    (let ((end (dex-invoke-virtual this :self "getSelectionEnd" "()I")))
      (java-return (if (dex-if-ltz end)
                     (dex-invoke-interface (dex-invoke-virtual this :self "getText" "()~Editable;")
                       "~Editable;" "length" "()I")
                     end))))
  (:method "enoughToFilter" "()Z" () (:public)
    (when (dex-if-eqz (java-field "tokenizer"))
      (java-return (dex-invoke-super this "~AutoCompleteTextView;" "enoughToFilter" "()Z")))
    (let ((text (dex-invoke-virtual this :self "getText" "()~Editable;")))
      (let ((end (java-self "cursor" this)))
        (java-return (b2i (dex-if-ge
                            (dex-sub-int end (dex-invoke-interface (java-field "tokenizer")
                                               "~MultiAutoCompleteTextView$Tokenizer;" "findTokenStart"
                                               "(~CharSequence;I)I" text end))
                            (dex-invoke-virtual this :self "getThreshold" "()I")))))))
  (:method "performFiltering" "(~CharSequence;I)V" (text key-code) (:protected)
    (when (or (dex-if-eqz (java-field "tokenizer")) (not (dex-if-nez (java-self "enoughToFilter" this))))
      (progn
        (if (dex-if-eqz (java-field "tokenizer"))
          (dex-invoke-super this "~AutoCompleteTextView;" "performFiltering" "(~CharSequence;I)V" text
            key-code)
          (dex-invoke-virtual this :self "dismissDropDown" "()V"))
        (java-return)))
    (let ((end (java-self "cursor" this)))
      (dex-invoke-virtual this :self "performFiltering" "(~CharSequence;III)V" text
        (dex-invoke-interface (java-field "tokenizer") "~MultiAutoCompleteTextView$Tokenizer;"
          "findTokenStart" "(~CharSequence;I)I" text end) end key-code)))
  (:method "performFiltering" "(~CharSequence;III)V" (text start end key-code) (:protected)
    (dex-invoke-virtual (dex-invoke-virtual this :self "getFilter" "()~Filter;") "~Filter;" "filter"
      "(~CharSequence;~Filter$FilterListener;)V"
      (dex-invoke-interface text "~CharSequence;" "subSequence" "(II)~CharSequence;" start end) this))
  (:method "performValidation" "()V" () (:public)
    (when (dex-if-eqz (java-field "tokenizer"))
      (dex-invoke-super this "~AutoCompleteTextView;" "performValidation" "()V")))
  (:method "replaceText" "(~CharSequence;)V" (text) (:protected)
    (when (dex-if-eqz (java-field "tokenizer"))
      (progn
        (dex-invoke-super this "~AutoCompleteTextView;" "replaceText" "(~CharSequence;)V" text)
        (java-return)))
    (let ((e (dex-invoke-virtual this :self "getText" "()~Editable;")))
      (let ((end (java-self "cursor" this)))
        (let ((start (dex-invoke-interface (java-field "tokenizer") "~MultiAutoCompleteTextView$Tokenizer;"
                       "findTokenStart" "(~CharSequence;I)I" e end)))
          (dex-invoke-interface e "~Editable;" "replace" "(II~CharSequence;)~Editable;" start end
            (dex-invoke-interface (java-field "tokenizer") "~MultiAutoCompleteTextView$Tokenizer;"
              "terminateToken" "(~CharSequence;)~CharSequence;" text))
          (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;I)V" e
            (dex-invoke-static "~Math;" "min" "(II)I" (dex-invoke-interface e "~Editable;" "length" "()I")
              (dex-add-int start (dex-invoke-interface
                                   (dex-invoke-interface (java-field "tokenizer")
                                     "~MultiAutoCompleteTextView$Tokenizer;" "terminateToken"
                                     "(~CharSequence;)~CharSequence;" text) "~CharSequence;" "length" "()I"))))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~MultiAutoCompleteTextView$Tokenizer;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t
    :outer "~MultiAutoCompleteTextView;")
  (:method "findTokenStart" "(~CharSequence;I)I" (text cursor) (:public :abstract))
  (:method "findTokenEnd" "(~CharSequence;I)I" (text cursor) (:public :abstract))
  (:method "terminateToken" "(~CharSequence;)~CharSequence;" (text) (:public :abstract)))
(java-class "Landroid/widget/MultiAutoCompleteTextView$CommaTokenizer;"
  (:super "~Object;" :interfaces ("~MultiAutoCompleteTextView$Tokenizer;") :access (:public :static) :source t
    :outer "~MultiAutoCompleteTextView;")
  (:super-init "()V" ())
  (:method "findTokenStart" "(~CharSequence;I)I" (text cursor) (:public)
    (let ((i cursor))
      (java-loop ((and
                    (dex-if-gtz i)
                    (dex-if-ne (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" (dex-sub-int i 1))
                      44)))
        (setq i (dex-sub-int i 1)))
      (java-loop ((and
                    (dex-if-lt i cursor)
                    (dex-if-eq (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" i) 32)))
        (setq i (dex-add-int i 1)))
      (java-return i)))
  (:method "findTokenEnd" "(~CharSequence;I)I" (text cursor) (:public)
    (let* ((i cursor))
      (java-loop ((dex-if-lt i (dex-invoke-interface text "~CharSequence;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" i) 44) (java-return i))))
    (java-return (dex-invoke-interface text "~CharSequence;" "length" "()I")))
  (:method "terminateToken" "(~CharSequence;)~CharSequence;" (text) (:public)
    (let ((i (dex-invoke-interface text "~CharSequence;" "length" "()I")))
      (java-loop ((and
                    (dex-if-gtz i)
                    (dex-if-eq (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" (dex-sub-int i 1))
                      32)))
        (setq i (dex-sub-int i 1)))
      (when (and
              (dex-if-gtz i)
              (dex-if-eq (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" (dex-sub-int i 1)) 44))
        (java-return text))
      (java-return (java-string ("~CharSequence;" text) ", ")))))
(java-class "~OverScroller;"
  (:super "~Object;" :access (:public) :source t)
  (:field "SPRING_DURATION" "I" (:private :static :final) 250)
  (:fields "~ScrollAxis;" (:private :final) "x" "y")
  (:field "interpolator" "~Interpolator;" (:private :final))
  (:field "deceleration" "F" (:private :final))
  (:fields "I" (:private) "minX" "maxX" "minY" "maxY")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~Interpolator;)V" context 0))
  (:method "<init>" "(~Context;~Interpolator;)V" (context interpolator) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~Interpolator;Z)V" context interpolator 1))
  (:method "<init>" "(~Context;~Interpolator;Z)V" (context interpolator flywheel) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" (java-new "~ScrollAxis;" "()V"))
    (java-set-field "y" (java-new "~ScrollAxis;" "()V"))
    (java-set-field "maxX" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxY" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "interpolator" interpolator)
    (let ((ppi (dex-mul-float
                 (dex-iget
                   (dex-invoke-virtual (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                     "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;") "~DisplayMetrics;" "density" "F")
                 (dex-const-float #x43200000))))
      (java-set-field "deceleration"
        (dex-mul-float
          (dex-mul-float
            (dex-mul-float (dex-sget "~SensorManager;" "GRAVITY_EARTH" "F") (dex-const-float #x421D7AE1)) ppi)
          (dex-invoke-static "~ViewConfiguration;" "getScrollFriction" "()F")))))
  (:method "setFriction" "(F)V" (friction) (:public))
  (:method "isFinished" "()Z" () (:public :final)
    (java-return (b2i (and
                        (dex-if-nez (dex-iget-boolean (java-field "x") "~ScrollAxis;" "finished" "Z"))
                        (dex-if-nez (dex-iget-boolean (java-field "y") "~ScrollAxis;" "finished" "Z"))))))
  (:method "forceFinished" "(Z)V" (finished) (:public :final)
    (let* ((%object-1 (java-field "x"))) (dex-iput-boolean %object-1 "~ScrollAxis;" "finished" "Z" finished))
    (let* ((%object-2 (java-field "y"))) (dex-iput-boolean %object-2 "~ScrollAxis;" "finished" "Z" finished)))
  (:method "getCurrX" "()I" () (:public :final)
    (java-return (dex-iget (java-field "x") "~ScrollAxis;" "curr" "I")))
  (:method "getCurrY" "()I" () (:public :final)
    (java-return (dex-iget (java-field "y") "~ScrollAxis;" "curr" "I")))
  (:method "getCurrVelocity" "()F" () (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (java-return (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                          (dex-float-to-double (dex-invoke-virtual (java-field "x")
                                                                 "~ScrollAxis;" "velocity" "(J)F" now))
                                          (dex-float-to-double (dex-invoke-virtual (java-field "y")
                                                                 "~ScrollAxis;" "velocity" "(J)F" now)))))))
  (:method "getStartX" "()I" () (:public :final)
    (java-return (dex-iget (java-field "x") "~ScrollAxis;" "start" "I")))
  (:method "getStartY" "()I" () (:public :final)
    (java-return (dex-iget (java-field "y") "~ScrollAxis;" "start" "I")))
  (:method "getFinalX" "()I" () (:public :final)
    (java-return (dex-iget (java-field "x") "~ScrollAxis;" "fin" "I")))
  (:method "getFinalY" "()I" () (:public :final)
    (java-return (dex-iget (java-field "y") "~ScrollAxis;" "fin" "I")))
  (:method "computeScrollOffset" "()Z" () (:public)
    (when (dex-if-nez (java-self "isFinished" this)) (java-return 0))
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "update" "(J~Interpolator;)Z" now
        (java-field "interpolator"))
      (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "update" "(J~Interpolator;)Z" now
        (java-field "interpolator"))
      (java-return 1)))
  (:method "startScroll" "(IIII)V" (start-x start-y dx dy) (:public)
    (dex-invoke-virtual this :self "startScroll" "(IIIII)V" start-x start-y dx dy 250))
  (:method "startScroll" "(IIIII)V" (start-x start-y dx dy duration) (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "startScroll" "(IIIJ)V" start-x dx duration now)
      (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "startScroll" "(IIIJ)V" start-y dy duration now)))
  (:method "springBack" "(IIIIII)Z" (start-x start-y min-x max-x min-y max-y) (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (let ((sx (java-static "spring" (java-field "x") start-x min-x max-x now)))
        (let ((sy (java-static "spring" (java-field "y") start-y min-y max-y now)))
          (java-set-field "minX" min-x)
          (java-set-field "maxX" max-x)
          (java-set-field "minY" min-y)
          (java-set-field "maxY" max-y)
          (java-return (b2i (or (dex-if-nez sx) (dex-if-nez sy))))))))
  (:method "spring" "(~ScrollAxis;IIIJ)Z" (a start min max now) (:private :static)
    (let ((target (dex-invoke-static "~Math;" "max" "(II)I" min
                    (dex-invoke-static "~Math;" "min" "(II)I" max start))))
      (when (dex-if-eq target start)
        (progn
          (dex-iput a "~ScrollAxis;" "curr" "I"
            (let ((%value-2 (let ((%value-1 start)) (dex-iput a "~ScrollAxis;" "fin" "I" %value-1) %value-1)))
              (dex-iput a "~ScrollAxis;" "start" "I" %value-2)
              %value-2))
          (dex-iput-boolean a "~ScrollAxis;" "finished" "Z" 1)
          (java-return 0)))
      (dex-invoke-virtual a "~ScrollAxis;" "startScroll" "(IIIJ)V" start (dex-sub-int target start)
        (java-sget "SPRING_DURATION") now)
      (java-return 1)))
  (:method "fling" "(IIIIIIII)V" (start-x start-y velocity-x velocity-y min-x max-x min-y max-y) (:public)
    (dex-invoke-virtual this :self "fling" "(IIIIIIIIII)V" start-x start-y velocity-x velocity-y min-x max-x
      min-y max-y 0 0))
  (:method "fling" "(IIIIIIIIII)V"
      (start-x start-y velocity-x velocity-y min-x max-x min-y max-y over-x over-y) (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (java-set-field "minX" min-x)
      (java-set-field "maxX" max-x)
      (java-set-field "minY" min-y)
      (java-set-field "maxY" max-y)
      (let ((v (dex-invoke-static "~Math;" "hypot" "(DD)D" (dex-int-to-double velocity-x)
                 (dex-int-to-double velocity-y))))
        (let ((ax (if (dex-if-gtz (dex-cmpl-double v (dex-int-to-double 0)))
                    (dex-double-to-float (dex-div-double
                                           (dex-float-to-double (dex-mul-float (java-field "deceleration")
                                                                  (dex-int-to-float (dex-invoke-static
                                                                                      "~Math;" "abs" "(I)I"
                                                                                      velocity-x)))) v))
                    (java-field "deceleration"))))
          (let ((ay (if (dex-if-gtz (dex-cmpl-double v (dex-int-to-double 0)))
                      (dex-double-to-float (dex-div-double
                                             (dex-float-to-double (dex-mul-float (java-field "deceleration")
                                                                    (dex-int-to-float (dex-invoke-static
                                                                                        "~Math;" "abs" "(I)I"
                                                                                        velocity-y)))) v))
                      (java-field "deceleration"))))
            (if (or (dex-if-lt start-x min-x) (dex-if-gt start-x max-x))
              (java-static "spring" (java-field "x") start-x min-x max-x now)
              (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "fling" "(IIIIFJ)V" start-x velocity-x min-x
                max-x (dex-invoke-static "~Math;" "max" "(FF)F" ax (dex-const-float #x3A83126F)) now))
            (if (or (dex-if-lt start-y min-y) (dex-if-gt start-y max-y))
              (java-static "spring" (java-field "y") start-y min-y max-y now)
              (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "fling" "(IIIIFJ)V" start-y velocity-y min-y
                max-y (dex-invoke-static "~Math;" "max" "(FF)F" ay (dex-const-float #x3A83126F)) now)))))))
  (:method "notifyHorizontalEdgeReached" "(III)V" (start-x final-x over-x) (:public)
    (java-static "spring" (java-field "x") start-x final-x final-x
      (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
  (:method "notifyVerticalEdgeReached" "(III)V" (start-y final-y over-y) (:public)
    (java-static "spring" (java-field "y") start-y final-y final-y
      (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
  (:method "isOverScrolled" "()Z" () (:public)
    (java-return (b2i (or
                        (and
                          (not (dex-if-nez (dex-iget-boolean (java-field "x") "~ScrollAxis;" "finished" "Z")))
                          (or
                            (dex-if-lt (dex-iget (java-field "x") "~ScrollAxis;" "curr" "I")
                              (java-field "minX"))
                            (dex-if-gt (dex-iget (java-field "x") "~ScrollAxis;" "curr" "I")
                              (java-field "maxX"))))
                        (and
                          (not (dex-if-nez (dex-iget-boolean (java-field "y") "~ScrollAxis;" "finished" "Z")))
                          (or
                            (dex-if-lt (dex-iget (java-field "y") "~ScrollAxis;" "curr" "I")
                              (java-field "minY"))
                            (dex-if-gt (dex-iget (java-field "y") "~ScrollAxis;" "curr" "I")
                              (java-field "maxY"))))))))
  (:method "abortAnimation" "()V" () (:public)
    (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "abort" "()V")
    (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "abort" "()V"))
  (:method "timePassed" "()I" () (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (java-return (dex-invoke-static "~Math;" "min" "(II)I"
                     (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "elapsed" "(J)I" now)
                     (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "elapsed" "(J)I" now)))))
  (:method "isScrollingInDirection" "(FF)Z" (xvel yvel) (:public)
    (let ((dx (dex-sub-int (dex-iget (java-field "x") "~ScrollAxis;" "fin" "I")
                (dex-iget (java-field "x") "~ScrollAxis;" "start" "I"))))
      (let ((dy (dex-sub-int (dex-iget (java-field "y") "~ScrollAxis;" "fin" "I")
                  (dex-iget (java-field "y") "~ScrollAxis;" "start" "I"))))
        (java-return (b2i (and
                            (and
                              (not (dex-if-nez (java-self "isFinished" this)))
                              (dex-if-eqz (dex-cmpl-float (dex-invoke-static "~Math;" "signum" "(F)F" xvel)
                                            (dex-invoke-static "~Math;" "signum" "(F)F" (dex-int-to-float dx)))))
                            (dex-if-eqz (dex-cmpl-float (dex-invoke-static "~Math;" "signum" "(F)F" yvel)
                                          (dex-invoke-static "~Math;" "signum" "(F)F" (dex-int-to-float dy)))))))))))
(java-class "~PopupMenu;"
  (:super "~Object;" :access (:public) :source t)
  (:field "anchor" "~View;" (:private :final))
  (:field "gravity" "I" (:private))
  (:field "showing" "Z" (:private))
  (:field "menuItemClickListener" "Landroid/widget/PopupMenu$OnMenuItemClickListener;" (:private))
  (:field "onDismissListener" "~PopupMenu$OnDismissListener;" (:private))
  (:method "<init>" "(~Context;~View;)V" (context anchor) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~View;I)V" context anchor
      (dex-sget "~Gravity;" "NO_GRAVITY" "I")))
  (:method "<init>" "(~Context;~View;I)V" (context anchor gravity) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~View;III)V" context anchor gravity 0 0))
  (:method "<init>" "(~Context;~View;III)V" (context anchor gravity popup-style-attr popup-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "anchor" anchor)
    (java-set-field "gravity" gravity))
  (:set "setGravity" "gravity" gravity)
  (:get "getGravity" "gravity")
  (:method "getDragToOpenListener" "()~View$OnTouchListener;" () (:public)
    (java-return (dex-invoke-custom "~View$OnTouchListener;" "onTouch" "(~View;~MotionEvent;)Z"
                   (:invoke-static :self "lambda$getDragToOpenListener$0" "(~View;~MotionEvent;)Z"))))
  (:method "show" "()V" () (:public) (java-set-field "showing" (b2i (dex-if-nez (java-field "anchor")))))
  (:method "dismiss" "()V" () (:public)
    (when (not (dex-if-nez (java-field "showing"))) (java-return))
    (java-set-field "showing" 0)
    (when (dex-if-nez (java-field "onDismissListener"))
      (dex-invoke-interface (java-field "onDismissListener") "~PopupMenu$OnDismissListener;" "onDismiss"
        "(~PopupMenu;)V" this)))
  (:set "setOnMenuItemClickListener" "menuItemClickListener" listener)
  (:set "setOnDismissListener" "onDismissListener" listener)
  (:method "setForceShowIcon" "(Z)V" (force-show-icon) (:public))
  (:method "lambda$getDragToOpenListener$0" "(~View;~MotionEvent;)Z" (v event) (:private :static :synthetic)
    (java-return 0)))
(java-class "Landroid/widget/PopupMenu$OnMenuItemClickListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~PopupMenu;")
  (:method "onMenuItemClick" "(~MenuItem;)Z" (item) (:public :abstract)))
(java-class "~PopupMenu$OnDismissListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~PopupMenu;")
  (:method "onDismiss" "(~PopupMenu;)V" (menu) (:public :abstract)))
(java-class "~PopupWindow;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("INPUT_METHOD_FROM_FOCUSABLE" 0) ("INPUT_METHOD_NEEDED" 1) ("INPUT_METHOD_NOT_NEEDED" 2))
  (:field "contentView" "~View;" (:private))
  (:fields "I" (:private) "width" "height" "animationStyle" "inputMethodMode" "softInputMode"
    "windowLayoutType")
  (:fields "Z" (:private) "showing" "focusable" "touchable" "outsideTouchable" "clippingEnabled"
    "overlapAnchor" "aboveAnchor" "touchModal" "clippedToScreen")
  (:field "elevation" "F" (:private))
  (:field "background" "~Drawable;" (:private))
  (:fields "~Transition;" (:private) "enterTransition" "exitTransition")
  (:field "epicenterBounds" "~Rect;" (:private))
  (:field "onDismissListener" "~PopupWindow$OnDismissListener;" (:private))
  (:field "touchInterceptor" "~View$OnTouchListener;" (:private))
  (:field "decor" "~PopupWindow$PopupDecorView;" (:private))
  (:field "windowManager" "~WindowManager;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "animationStyle" -1)
    (java-set-field "inputMethodMode" (java-sget "INPUT_METHOD_FROM_FOCUSABLE"))
    (java-set-field "windowLayoutType" 1000)
    (java-set-field "touchable" 1)
    (java-set-field "clippingEnabled" 1)
    (java-set-field "touchModal" 1))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~View;II)V" 0 0 0))
  (:method "<init>" "(~View;)V" (content-view) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~View;II)V" content-view 0 0))
  (:method "<init>" "(II)V" (width height) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~View;II)V" 0 width height))
  (:method "<init>" "(~View;II)V" (content-view width height) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~View;IIZ)V" content-view width height 0))
  (:method "<init>" "(~View;IIZ)V" (content-view width height focusable) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "animationStyle" -1)
    (java-set-field "inputMethodMode" (java-sget "INPUT_METHOD_FROM_FOCUSABLE"))
    (java-set-field "windowLayoutType" 1000)
    (java-set-field "touchable" 1)
    (java-set-field "clippingEnabled" 1)
    (java-set-field "touchModal" 1)
    (java-set-field "contentView" content-view)
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "focusable" focusable))
  (:set "setEnterTransition" "enterTransition" enter-transition)
  (:get "getEnterTransition" "enterTransition")
  (:set "setExitTransition" "exitTransition" exit-transition)
  (:get "getExitTransition" "exitTransition")
  (:method "setEpicenterBounds" "(~Rect;)V" (bounds) (:public)
    (java-set-field "epicenterBounds" (if (dex-if-nez bounds) (java-new "~Rect;" "(~Rect;)V" bounds) 0)))
  (:method "getEpicenterBounds" "()~Rect;" () (:public)
    (java-return (if (dex-if-nez (java-field "epicenterBounds"))
                   (java-new "~Rect;" "(~Rect;)V" (java-field "epicenterBounds"))
                   0)))
  (:get "getBackground" "background")
  (:set "setBackgroundDrawable" "background" background)
  (:get "getElevation" "elevation")
  (:set "setElevation" "elevation" elevation)
  (:get "getAnimationStyle" "animationStyle")
  (:set "setAnimationStyle" "animationStyle" animation-style)
  (:get "getContentView" "contentView")
  (:method "setContentView" "(~View;)V" (content-view) (:public)
    (when (not (dex-if-nez (java-field "showing"))) (java-set-field "contentView" content-view)))
  (:set "setTouchInterceptor" "touchInterceptor" l)
  (:get "isFocusable" "focusable")
  (:set "setFocusable" "focusable" focusable)
  (:get "getInputMethodMode" "inputMethodMode")
  (:set "setInputMethodMode" "inputMethodMode" mode)
  (:set "setSoftInputMode" "softInputMode" mode)
  (:get "getSoftInputMode" "softInputMode")
  (:get "isTouchable" "touchable")
  (:set "setTouchable" "touchable" touchable)
  (:get "isOutsideTouchable" "outsideTouchable")
  (:set "setOutsideTouchable" "outsideTouchable" touchable)
  (:get "isClippingEnabled" "clippingEnabled")
  (:set "setClippingEnabled" "clippingEnabled" enabled)
  (:set "setIsClippedToScreen" "clippedToScreen" enabled)
  (:get "isClippedToScreen" "clippedToScreen")
  (:set "setOverlapAnchor" "overlapAnchor" overlap-anchor)
  (:get "getOverlapAnchor" "overlapAnchor")
  (:set "setTouchModal" "touchModal" touch-modal)
  (:get "isTouchModal" "touchModal")
  (:set "setWindowLayoutType" "windowLayoutType" layout-type)
  (:get "getWindowLayoutType" "windowLayoutType")
  (:get "getHeight" "height")
  (:set "setHeight" "height" height)
  (:get "getWidth" "width")
  (:set "setWidth" "width" width)
  (:get "isAboveAnchor" "aboveAnchor")
  (:get "isShowing" "showing")
  (:method "showAtLocation" "(~View;III)V" (parent gravity x y) (:public)
    (dex-invoke-direct this :self "showAtLocation" "(~IBinder;III~Context;)V"
      (dex-invoke-virtual parent "~View;" "getWindowToken" "()~IBinder;") gravity x y
      (dex-invoke-virtual parent "~View;" "getContext" "()~Context;")))
  (:method "showAtLocation" "(~IBinder;III~Context;)V" (token gravity x y context) (:private)
    (when (or (dex-if-nez (java-field "showing")) (dex-if-eqz (java-field "contentView"))) (java-return))
    (java-set-field "aboveAnchor" 0)
    (let ((p (java-self "params" this token)))
      (dex-iput p "~WindowManager$LayoutParams;" "gravity" "I"
        (if (dex-if-eq gravity (dex-sget "~Gravity;" "NO_GRAVITY" "I"))
          (dex-or-int (dex-sget "~Gravity;" "TOP" "I") (dex-sget "~Gravity;" "START" "I"))
          gravity))
      (dex-iput p "~WindowManager$LayoutParams;" "x" "I" x)
      (dex-iput p "~WindowManager$LayoutParams;" "y" "I" y)
      (java-self "attach" this p context)))
  (:method "showAsDropDown" "(~View;)V" (anchor) (:public)
    (dex-invoke-virtual this :self "showAsDropDown" "(~View;II)V" anchor 0 0))
  (:method "showAsDropDown" "(~View;II)V" (anchor xoff yoff) (:public)
    (dex-invoke-virtual this :self "showAsDropDown" "(~View;III)V" anchor xoff yoff
      (dex-or-int (dex-sget "~Gravity;" "TOP" "I") (dex-sget "~Gravity;" "START" "I"))))
  (:method "showAsDropDown" "(~View;III)V" (anchor xoff yoff gravity) (:public)
    (when (or (dex-if-nez (java-field "showing")) (dex-if-eqz (java-field "contentView"))) (java-return))
    (let ((p (java-self "params" this (dex-invoke-virtual anchor "~View;" "getWindowToken" "()~IBinder;"))))
      (dex-iput p "~WindowManager$LayoutParams;" "gravity" "I"
        (dex-or-int (dex-sget "~Gravity;" "TOP" "I") (dex-sget "~Gravity;" "START" "I")))
      (java-self "place" this anchor xoff yoff gravity p)
      (java-self "attach" this p (dex-invoke-virtual anchor "~View;" "getContext" "()~Context;"))))
  (:method "place" "(~View;III~WindowManager$LayoutParams;)V" (anchor xoff yoff gravity p) (:private)
    (let ((frame (java-new "~Rect;" "()V")))
      (dex-invoke-virtual anchor "~View;" "getWindowVisibleDisplayFrame" "(~Rect;)V" frame)
      (let ((at (dex-new-array "[I" 2)))
        (dex-invoke-virtual anchor "~View;" "getLocationOnScreen" "([I)V" at)
        (let ((w (if (dex-if-gtz (dex-iget p "~ViewGroup$LayoutParams;" "width" "I"))
                   (dex-iget p "~ViewGroup$LayoutParams;" "width" "I")
                   (java-self "measured" this 1))))
          (let ((h (if (dex-if-gtz (dex-iget p "~ViewGroup$LayoutParams;" "height" "I"))
                     (dex-iget p "~ViewGroup$LayoutParams;" "height" "I")
                     (java-self "measured" this 0))))
            (let ((below (dex-sub-int
                           (dex-sub-int (dex-iget frame "~Rect;" "bottom" "I")
                             (dex-add-int (dex-aget at 1)
                               (dex-invoke-virtual anchor "~View;" "getHeight" "()I"))) yoff)))
              (let ((above (dex-add-int (dex-sub-int (dex-aget at 1) (dex-iget frame "~Rect;" "top" "I")) yoff)))
                (java-set-field "aboveAnchor" (b2i (and (dex-if-gt h below) (dex-if-gt above below))))
                (let ((horizontal (dex-and-int
                                    (dex-invoke-static "~Gravity;" "getAbsoluteGravity" "(II)I" gravity
                                      (dex-invoke-virtual anchor "~View;" "getLayoutDirection" "()I"))
                                    (dex-sget "~Gravity;" "HORIZONTAL_GRAVITY_MASK" "I"))))
                  (dex-iput p "~WindowManager$LayoutParams;" "x" "I"
                    (dex-add-int (dex-add-int (dex-aget at 0) xoff)
                      (if (dex-if-eq horizontal (dex-sget "~Gravity;" "RIGHT" "I"))
                        (dex-sub-int (dex-invoke-virtual anchor "~View;" "getWidth" "()I") w)
                        0)))
                  (dex-iput p "~WindowManager$LayoutParams;" "y" "I"
                    (if (dex-if-nez (java-field "aboveAnchor"))
                      (dex-sub-int (dex-sub-int (dex-aget at 1) h) yoff)
                      (dex-add-int
                        (dex-add-int (dex-aget at 1) (dex-invoke-virtual anchor "~View;" "getHeight" "()I"))
                        yoff)))))))))))
  (:method "measured" "(Z)I" (width) (:private)
    (let ((m (dex-invoke-static "~Device;" "metrics" "()~DisplayMetrics;")))
      (let ((spec-w (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                      (dex-iget m "~DisplayMetrics;" "widthPixels" "I")
                      (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))))
        (let ((spec-h (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                        (dex-iget m "~DisplayMetrics;" "heightPixels" "I")
                        (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))))
          (let ((v (if (dex-if-nez (java-field "decor")) (java-field "decor") (java-field "contentView"))))
            (dex-invoke-virtual v "~View;" "measure" "(II)V" spec-w spec-h)
            (java-return (if (dex-if-nez width)
                           (dex-invoke-virtual v "~View;" "getMeasuredWidth" "()I")
                           (dex-invoke-virtual v "~View;" "getMeasuredHeight" "()I"))))))))
  (:method "params" "(~IBinder;)~WindowManager$LayoutParams;" (token) (:private)
    (let ((p (java-new "~WindowManager$LayoutParams;" "()V")))
      (dex-iput p "~ViewGroup$LayoutParams;" "width" "I" (java-field "width"))
      (dex-iput p "~ViewGroup$LayoutParams;" "height" "I" (java-field "height"))
      (dex-iput p "~WindowManager$LayoutParams;" "type" "I" (java-field "windowLayoutType"))
      (dex-iput-object p "~WindowManager$LayoutParams;" "token" "~IBinder;" token)
      (dex-iput p "~WindowManager$LayoutParams;" "softInputMode" "I" (java-field "softInputMode"))
      (dex-iput p "~WindowManager$LayoutParams;" "format" "I" (dex-sget "~PixelFormat;" "TRANSLUCENT" "I"))
      (dex-iput p "~WindowManager$LayoutParams;" "flags" "I" (java-self "flags" this))
      (java-return p)))
  (:method "flags" "()I" () (:private)
    (let ((f 0))
      (when (not (dex-if-nez (java-field "focusable")))
        (setq f (dex-or-int f (dex-sget "~WindowManager$LayoutParams;" "FLAG_NOT_FOCUSABLE" "I"))))
      (when (not (dex-if-nez (java-field "touchable")))
        (setq f (dex-or-int f (dex-sget "~WindowManager$LayoutParams;" "FLAG_NOT_TOUCHABLE" "I"))))
      (when (dex-if-nez (java-field "outsideTouchable"))
        (setq f (dex-or-int f (dex-sget "~WindowManager$LayoutParams;" "FLAG_WATCH_OUTSIDE_TOUCH" "I"))))
      (when (or (not (dex-if-nez (java-field "clippingEnabled"))) (dex-if-nez (java-field "clippedToScreen")))
        (setq f (dex-or-int f (dex-sget "~WindowManager$LayoutParams;" "FLAG_LAYOUT_NO_LIMITS" "I"))))
      (when (not (dex-if-nez (java-field "touchModal")))
        (setq f (dex-or-int f (dex-sget "~WindowManager$LayoutParams;" "FLAG_NOT_TOUCH_MODAL" "I"))))
      (java-return f)))
  (:method "attach" "(~WindowManager$LayoutParams;~Context;)V" (p context) (:private)
    :form
    (let ((old 0))
      (block method
        (when (dex-if-eqz (dex-iget-object p "~WindowManager$LayoutParams;" "token" "~IBinder;"))
          (dex-throw (java-new "Landroid/view/WindowManager$BadTokenException;" "(~String;)V"
                       (dex-const-string
                         "Unable to add window -- token null is not valid; is your activity running?"))))
        (let ((c (if (dex-if-nez context)
                   context
                   (dex-invoke-virtual (java-field "contentView") "~View;" "getContext" "()~Context;"))))
          (java-set-field "decor" (java-new "~PopupWindow$PopupDecorView;" "(~PopupWindow;~Context;)V" this c))
          (when (java-instance old "~ViewGroup;"
                  (dex-invoke-virtual (java-field "contentView") "~View;" "getParent" "()~ViewParent;"))
            (dex-invoke-virtual old "~ViewGroup;" "removeView" "(~View;)V" (java-field "contentView")))
          (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "addView"
            "(~View;~ViewGroup$LayoutParams;)V" (java-field "contentView")
            (java-new "~ViewGroup$LayoutParams;" "(II)V"
              (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")
              (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")))
          (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "setBackground"
            "(~Drawable;)V" (java-field "background"))
          (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "setElevation" "(F)V"
            (java-field "elevation"))
          (java-set-field "windowManager"
            (dex-check-cast "~WindowManager;"
              (dex-invoke-virtual c "~Context;" "getSystemService" "(~String;)~Object;"
                (dex-sget-object "~Context;" "WINDOW_SERVICE" "~String;"))))
          (dex-invoke-interface (java-field "windowManager") "~WindowManager;" "addView"
            "(~View;~ViewGroup$LayoutParams;)V" (java-field "decor") p)
          (java-set-field "showing" 1)))))
  (:method "getMaxAvailableHeight" "(~View;)I" (anchor) (:public)
    (java-return (dex-invoke-virtual this :self "getMaxAvailableHeight" "(~View;I)I" anchor 0)))
  (:method "getMaxAvailableHeight" "(~View;I)I" (anchor y-offset) (:public)
    (java-return (dex-invoke-virtual this :self "getMaxAvailableHeight" "(~View;IZ)I" anchor y-offset 0)))
  (:method "getMaxAvailableHeight" "(~View;IZ)I" (anchor y-offset ignore-bottom-decorations) (:public)
    (let ((frame (java-new "~Rect;" "()V")))
      (dex-invoke-virtual anchor "~View;" "getWindowVisibleDisplayFrame" "(~Rect;)V" frame)
      (let ((at (dex-new-array "[I" 2)))
        (dex-invoke-virtual anchor "~View;" "getLocationOnScreen" "([I)V" at)
        (let ((below (dex-sub-int
                       (dex-sub-int (dex-iget frame "~Rect;" "bottom" "I")
                         (dex-add-int (dex-aget at 1) (dex-invoke-virtual anchor "~View;" "getHeight" "()I")))
                       y-offset)))
          (let ((above (dex-add-int (dex-sub-int (dex-aget at 1) (dex-iget frame "~Rect;" "top" "I")) y-offset)))
            (let ((space (dex-invoke-static "~Math;" "max" "(II)I" below above)))
              (when (dex-if-nez (java-field "background"))
                (let ((pad (java-new "~Rect;" "()V")))
                  (dex-invoke-virtual (java-field "background") "~Drawable;" "getPadding" "(~Rect;)Z" pad)
                  (setq space (dex-sub-int space (dex-add-int (dex-iget pad "~Rect;" "top" "I")
                                                   (dex-iget pad "~Rect;" "bottom" "I"))))))
              (java-return space)))))))
  (:method "dismiss" "()V" () (:public)
    (when (not (dex-if-nez (java-field "showing"))) (java-return))
    (java-set-field "showing" 0)
    (let ((d (java-field "decor")))
      (java-set-field "decor" 0)
      (dex-invoke-interface (java-field "windowManager") "~WindowManager;" "removeViewImmediate" "(~View;)V" d)
      (dex-invoke-virtual d "~PopupWindow$PopupDecorView;" "removeView" "(~View;)V" (java-field "contentView"))
      (when (dex-if-nez (java-field "onDismissListener"))
        (dex-invoke-interface (java-field "onDismissListener") "~PopupWindow$OnDismissListener;" "onDismiss"
          "()V"))))
  (:set "setOnDismissListener" "onDismissListener" on-dismiss-listener)
  (:method "update" "()V" () (:public)
    (when (not (dex-if-nez (java-field "showing"))) (java-return))
    (let ((p (dex-check-cast "~WindowManager$LayoutParams;"
               (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "getLayoutParams"
                 "()~ViewGroup$LayoutParams;"))))
      (dex-iput p "~WindowManager$LayoutParams;" "flags" "I" (java-self "flags" this))
      (dex-iput p "~WindowManager$LayoutParams;" "softInputMode" "I" (java-field "softInputMode"))
      (dex-invoke-interface (java-field "windowManager") "~WindowManager;" "updateViewLayout"
        "(~View;~ViewGroup$LayoutParams;)V" (java-field "decor") p)))
  (:method "update" "(II)V" (width height) (:public)
    (when (not (dex-if-nez (java-field "showing")))
      (progn (java-self "setWidth" this width) (java-self "setHeight" this height) (java-return)))
    (let ((p (dex-check-cast "~WindowManager$LayoutParams;"
               (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "getLayoutParams"
                 "()~ViewGroup$LayoutParams;"))))
      (dex-invoke-virtual this :self "update" "(IIIIZ)V" (dex-iget p "~WindowManager$LayoutParams;" "x" "I")
        (dex-iget p "~WindowManager$LayoutParams;" "y" "I") width height 0)))
  (:method "update" "(IIII)V" (x y width height) (:public)
    (dex-invoke-virtual this :self "update" "(IIIIZ)V" x y width height 0))
  (:method "update" "(IIIIZ)V" (x y width height force) (:public)
    (when (dex-if-gez width) (java-set-field "width" width))
    (when (dex-if-gez height) (java-set-field "height" height))
    (when (not (dex-if-nez (java-field "showing"))) (java-return))
    (let ((p (dex-check-cast "~WindowManager$LayoutParams;"
               (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "getLayoutParams"
                 "()~ViewGroup$LayoutParams;"))))
      (when (dex-if-gez width) (dex-iput p "~ViewGroup$LayoutParams;" "width" "I" width))
      (when (dex-if-gez height) (dex-iput p "~ViewGroup$LayoutParams;" "height" "I" height))
      (when (or (dex-if-ne x -1) (dex-if-ne y -1))
        (progn
          (dex-iput p "~WindowManager$LayoutParams;" "x" "I" x)
          (dex-iput p "~WindowManager$LayoutParams;" "y" "I" y)))
      (dex-iput p "~WindowManager$LayoutParams;" "flags" "I" (java-self "flags" this))
      (dex-invoke-interface (java-field "windowManager") "~WindowManager;" "updateViewLayout"
        "(~View;~ViewGroup$LayoutParams;)V" (java-field "decor") p)))
  (:method "update" "(~View;II)V" (anchor width height) (:public)
    (dex-invoke-virtual this :self "update" "(~View;IIII)V" anchor 0 0 width height))
  (:method "update" "(~View;IIII)V" (anchor xoff yoff width height) (:public)
    (when (dex-if-gez width) (java-set-field "width" width))
    (when (dex-if-gez height) (java-set-field "height" height))
    (when (not (dex-if-nez (java-field "showing"))) (java-return))
    (let ((p (dex-check-cast "~WindowManager$LayoutParams;"
               (dex-invoke-virtual (java-field "decor") "~PopupWindow$PopupDecorView;" "getLayoutParams"
                 "()~ViewGroup$LayoutParams;"))))
      (when (dex-if-gez width) (dex-iput p "~ViewGroup$LayoutParams;" "width" "I" width))
      (when (dex-if-gez height) (dex-iput p "~ViewGroup$LayoutParams;" "height" "I" height))
      (java-self "place" this anchor xoff yoff
        (dex-or-int (dex-sget "~Gravity;" "TOP" "I") (dex-sget "~Gravity;" "START" "I")) p)
      (dex-invoke-interface (java-field "windowManager") "~WindowManager;" "updateViewLayout"
        "(~View;~ViewGroup$LayoutParams;)V" (java-field "decor") p))))
(java-class "~PopupWindow$OnDismissListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~PopupWindow;")
  (:method "onDismiss" "()V" () (:public :abstract)))
(java-class "~PopupWindow$PopupDecorView;"
  (:super "~FrameLayout;" :access (:private :final) :source t :outer "~PopupWindow;")
  (:field "this$0" "~PopupWindow;" (:final :synthetic))
  (:method "<init>" "(~PopupWindow;~Context;)V" (%outer context) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;)V" context))
  (:method "dispatchKeyEvent" "(~KeyEvent;)Z" (event) (:public)
    (when (dex-if-eq (dex-invoke-virtual event "~KeyEvent;" "getKeyCode" "()I")
            (dex-sget "~KeyEvent;" "KEYCODE_BACK" "I"))
      (progn
        (when (and
                (dex-if-eq (dex-invoke-virtual event "~KeyEvent;" "getAction" "()I")
                  (dex-sget "~KeyEvent;" "ACTION_UP" "I"))
                (not (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isCanceled" "()Z"))))
          (dex-invoke-virtual (java-field "this$0") "~PopupWindow;" "dismiss" "()V"))
        (java-return 1)))
    (java-return (dex-invoke-super this "~FrameLayout;" "dispatchKeyEvent" "(~KeyEvent;)Z" event)))
  (:method "dispatchTouchEvent" "(~MotionEvent;)Z" (event) (:public)
    (when (and
            (dex-if-nez (dex-iget-object (java-field "this$0") "~PopupWindow;" "touchInterceptor"
                          "~View$OnTouchListener;"))
            (dex-if-nez (dex-invoke-interface
                          (dex-iget-object (java-field "this$0") "~PopupWindow;" "touchInterceptor"
                            "~View$OnTouchListener;") "~View$OnTouchListener;" "onTouch"
                          "(~View;~MotionEvent;)Z" this event)))
      (java-return 1))
    (java-return (dex-invoke-super this "~FrameLayout;" "dispatchTouchEvent" "(~MotionEvent;)Z" event)))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (event) (:public)
    (let ((x (dex-float-to-int (dex-invoke-virtual event "~MotionEvent;" "getX" "()F"))))
      (let ((y (dex-float-to-int (dex-invoke-virtual event "~MotionEvent;" "getY" "()F"))))
        (let ((outside-down (b2i (and
                                   (dex-if-eq (dex-invoke-virtual event "~MotionEvent;" "getAction" "()I")
                                     (dex-sget "~MotionEvent;" "ACTION_DOWN" "I"))
                                   (or
                                     (or
                                       (or
                                         (dex-if-ltz x)
                                         (dex-if-ge x (dex-invoke-virtual this :self "getWidth" "()I")))
                                       (dex-if-ltz y))
                                     (dex-if-ge y (dex-invoke-virtual this :self "getHeight" "()I")))))))
          (when (or
                  (dex-if-nez outside-down)
                  (dex-if-eq (dex-invoke-virtual event "~MotionEvent;" "getAction" "()I")
                    (dex-sget "~MotionEvent;" "ACTION_OUTSIDE" "I")))
            (progn (dex-invoke-virtual (java-field "this$0") "~PopupWindow;" "dismiss" "()V") (java-return 1)))
          (java-return (dex-invoke-super this "~FrameLayout;" "onTouchEvent" "(~MotionEvent;)Z" event)))))))
(java-class "~ProgressBar;"
  (:super "~View;" :access (:public) :source t)
  (:field "MAX_LEVEL" "I" (:private :static :final) 10000)
  (:fields "I" (:private) "min" "max" "progress" "secondaryProgress")
  (:fields "Z" (:private) "indeterminate" "onlyIndeterminate")
  (:fields "~Drawable;" (:private) "progressDrawable" "indeterminateDrawable")
  (:fields "~ColorStateList;" (:private) "progressTint" "indeterminateTint" "progressBackgroundTint"
    "secondaryProgressTint")
  (:fields "~PorterDuff$Mode;" (:private) "progressTintMode" "progressBackgroundTintMode"
    "indeterminateTintMode")
  (:field "ID_BACKGROUND" "I" (:private :static :final) 16908288)
  (:field "ID_SECONDARY_PROGRESS" "I" (:private :static :final) 16908303)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "max" 100)
    (when (dex-if-nez attrs)
      (let ((ns (dex-const-string "http://schemas.android.com/apk/res/android")))
        (java-set-field "max" (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue"
                                "(~String;~String;I)I" ns (dex-const-string "max") (java-field "max")))
        (java-set-field "progress"
          (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue" "(~String;~String;I)I" ns
            (dex-const-string "progress") 0))
        (java-set-field "indeterminate"
          (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z" ns
            (dex-const-string "indeterminate") 0))
        (java-set-field "onlyIndeterminate"
          (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z" ns
            (dex-const-string "indeterminateOnly") 0)))))
  (:get "isIndeterminate" "indeterminate" (:public :synchronized))
  (:method "setIndeterminate" "(Z)V" (indeterminate) (:public :synchronized)
    (when (and
            (or (not (dex-if-nez (java-field "onlyIndeterminate"))) (dex-if-nez indeterminate))
            (dex-if-ne indeterminate (java-field "indeterminate")))
      (progn
        (java-set-field "indeterminate" indeterminate)
        (java-self "animateIndeterminate" this)
        (dex-invoke-virtual this :self "invalidate" "()V"))))
  (:method "animateIndeterminate" "()V" () (:private)
    :form
    (let ((a 0))
      (block method
        (when (java-instance a "~Animatable;" (java-field "indeterminateDrawable"))
          (if (and
                (dex-if-nez (java-field "indeterminate"))
                (dex-if-nez (dex-invoke-virtual this :self "isAttachedToWindow" "()Z")))
            (dex-invoke-interface a "~Animatable;" "start" "()V")
            (dex-invoke-interface a "~Animatable;" "stop" "()V"))))))
  (:get "getIndeterminateDrawable" "indeterminateDrawable")
  (:method "setIndeterminateDrawable" "(~Drawable;)V" (d) (:public)
    (when (dex-if-eq (java-field "indeterminateDrawable") d) (java-return))
    (when (dex-if-nez (java-field "indeterminateDrawable"))
      (dex-invoke-virtual (java-field "indeterminateDrawable") "~Drawable;" "setCallback"
        "(~Drawable$Callback;)V" 0))
    (java-set-field "indeterminateDrawable" d)
    (when (dex-if-nez d)
      (progn
        (dex-invoke-virtual d "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (when (dex-if-nez (java-field "indeterminateTint"))
          (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V"
            (java-field "indeterminateTint")))))
    (java-self "animateIndeterminate" this)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getProgressDrawable" "progressDrawable")
  (:method "setProgressDrawable" "(~Drawable;)V" (d) (:public)
    (when (dex-if-eq (java-field "progressDrawable") d) (java-return))
    (when (dex-if-nez (java-field "progressDrawable"))
      (dex-invoke-virtual (java-field "progressDrawable") "~Drawable;" "setCallback" "(~Drawable$Callback;)V"
        0))
    (java-set-field "progressDrawable" d)
    (when (dex-if-nez d)
      (progn
        (dex-invoke-virtual d "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (when (dex-if-nez (java-field "progressTint"))
          (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V" (java-field "progressTint")))
        (java-self "refreshLevel" this)))
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "setProgressTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "progressTint" tint)
    (when (dex-if-nez (java-field "progressDrawable"))
      (dex-invoke-virtual (java-field "progressDrawable") "~Drawable;" "setTintList" "(~ColorStateList;)V"
        tint)))
  (:get "getProgressTintList" "progressTint")
  (:method "setProgressTintMode" "(~PorterDuff$Mode;)V" (mode) (:public)
    (java-set-field "progressTintMode" mode)
    (when (and (dex-if-nez (java-field "progressDrawable")) (dex-if-nez mode))
      (dex-invoke-virtual (java-field "progressDrawable") "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V"
        mode)))
  (:get "getProgressTintMode" "progressTintMode")
  (:method "setProgressBackgroundTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "progressBackgroundTint" tint)
    (let ((d (java-self "layer" this (java-sget "ID_BACKGROUND"))))
      (when (dex-if-nez d) (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V" tint))))
  (:get "getProgressBackgroundTintList" "progressBackgroundTint")
  (:method "setProgressBackgroundTintMode" "(~PorterDuff$Mode;)V" (mode) (:public)
    (java-set-field "progressBackgroundTintMode" mode)
    (let ((d (java-self "layer" this (java-sget "ID_BACKGROUND"))))
      (when (and (dex-if-nez d) (dex-if-nez mode))
        (dex-invoke-virtual d "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" mode))))
  (:get "getProgressBackgroundTintMode" "progressBackgroundTintMode")
  (:method "setSecondaryProgressTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "secondaryProgressTint" tint)
    (let ((d (java-self "layer" this (java-sget "ID_SECONDARY_PROGRESS"))))
      (when (dex-if-nez d) (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V" tint))))
  (:get "getSecondaryProgressTintList" "secondaryProgressTint")
  (:method "setIndeterminateTintMode" "(~PorterDuff$Mode;)V" (mode) (:public)
    (java-set-field "indeterminateTintMode" mode)
    (when (and (dex-if-nez (java-field "indeterminateDrawable")) (dex-if-nez mode))
      (dex-invoke-virtual (java-field "indeterminateDrawable") "~Drawable;" "setTintMode"
        "(~PorterDuff$Mode;)V" mode)))
  (:get "getIndeterminateTintMode" "indeterminateTintMode")
  (:method "layer" "(I)~Drawable;" (id) (:private)
    :form
    (let ((l 0))
      (block method
        (java-return (if (java-instance l "~LayerDrawable;" (java-field "progressDrawable"))
                       (dex-invoke-virtual l "~LayerDrawable;" "findDrawableByLayerId" "(I)~Drawable;" id)
                       0)))))
  (:method "setIndeterminateTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "indeterminateTint" tint)
    (when (dex-if-nez (java-field "indeterminateDrawable"))
      (dex-invoke-virtual (java-field "indeterminateDrawable") "~Drawable;" "setTintList"
        "(~ColorStateList;)V" tint)))
  (:get "getIndeterminateTintList" "indeterminateTint")
  (:method "setProgress" "(I)V" (progress) (:public :synchronized)
    (java-self "setProgressInternal" this progress 0))
  (:method "setProgress" "(IZ)V" (progress animate) (:public)
    (java-self "setProgressInternal" this progress 0))
  (:method "setProgressInternal" "(IZ)Z" (progress from-user) (:synchronized)
    (when (dex-if-nez (java-field "indeterminate")) (java-return 0))
    (setq progress (dex-invoke-static "~Math;" "max" "(II)I" (java-field "min")
                     (dex-invoke-static "~Math;" "min" "(II)I" (java-field "max") progress)))
    (when (dex-if-eq progress (java-field "progress")) (java-return 0))
    (java-set-field "progress" progress)
    (java-self "refreshLevel" this)
    (java-self "onProgressRefresh" this from-user)
    (java-return 1))
  (:method "onProgressRefresh" "(Z)V" (from-user) ())
  (:method "setSecondaryProgress" "(I)V" (secondary-progress) (:public :synchronized)
    (when (dex-if-nez (java-field "indeterminate")) (java-return))
    (java-set-field "secondaryProgress"
      (dex-invoke-static "~Math;" "max" "(II)I" (java-field "min")
        (dex-invoke-static "~Math;" "min" "(II)I" (java-field "max") secondary-progress)))
    (java-self "refreshLevel" this))
  (:method "getProgress" "()I" () (:public :synchronized)
    (java-return (if (dex-if-nez (java-field "indeterminate")) 0 (java-field "progress"))))
  (:method "getSecondaryProgress" "()I" () (:public :synchronized)
    (java-return (if (dex-if-nez (java-field "indeterminate")) 0 (java-field "secondaryProgress"))))
  (:get "getMin" "min" (:public :synchronized))
  (:get "getMax" "max" (:public :synchronized))
  (:method "setMin" "(I)V" (min) (:public :synchronized)
    (java-set-field "min" (dex-invoke-static "~Math;" "min" "(II)I" min (java-field "max")))
    (when (dex-if-lt (java-field "progress") (java-field "min"))
      (java-self "setProgressInternal" this (java-field "min") 0))
    (java-self "refreshLevel" this))
  (:method "setMax" "(I)V" (max) (:public :synchronized)
    (java-set-field "max" (dex-invoke-static "~Math;" "max" "(II)I" max (java-field "min")))
    (when (dex-if-gt (java-field "progress") (java-field "max"))
      (java-set-field "progress" (java-field "max")))
    (when (dex-if-gt (java-field "secondaryProgress") (java-field "max"))
      (java-set-field "secondaryProgress" (java-field "max")))
    (java-self "refreshLevel" this))
  (:method "incrementProgressBy" "(I)V" (diff) (:public :final :synchronized)
    (dex-invoke-virtual this :self "setProgress" "(I)V" (dex-add-int (java-field "progress") diff)))
  (:method "incrementSecondaryProgressBy" "(I)V" (diff) (:public :final :synchronized)
    (java-self "setSecondaryProgress" this (dex-add-int (java-field "secondaryProgress") diff)))
  (:method "level" "(I)I" (value) ()
    (let ((range (dex-sub-int (java-field "max") (java-field "min"))))
      (java-return (if (dex-if-gtz range)
                     (dex-long-to-int (dex-div-long
                                        (dex-mul-long (dex-int-to-long (dex-sub-int value (java-field "min")))
                                          (dex-int-to-long (java-sget "MAX_LEVEL"))) (dex-int-to-long range)))
                     0))))
  (:method "refreshLevel" "()V" () (:private)
    (when (dex-if-nez (java-field "progressDrawable"))
      (dex-invoke-virtual (java-field "progressDrawable") "~Drawable;" "setLevel" "(I)Z"
        (java-self "level" this (java-field "progress"))))
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "onAttachedToWindow" "()V" () (:protected)
    (dex-invoke-super this "~View;" "onAttachedToWindow" "()V")
    (java-self "animateIndeterminate" this))
  (:method "onDetachedFromWindow" "()V" () (:protected)
    :form
    (let ((a 0))
      (block method
        (when (java-instance a "~Animatable;" (java-field "indeterminateDrawable"))
          (dex-invoke-interface a "~Animatable;" "stop" "()V"))
        (dex-invoke-super this "~View;" "onDetachedFromWindow" "()V"))))
  (:method "verifyDrawable" "(~Drawable;)Z" (who) (:protected)
    (java-return (b2i (or
                        (or
                          (dex-if-eq who (java-field "progressDrawable"))
                          (dex-if-eq who (java-field "indeterminateDrawable")))
                        (dex-if-nez (dex-invoke-super this "~View;" "verifyDrawable" "(~Drawable;)Z" who))))))
  (:method "drawableStateChanged" "()V" () (:protected)
    (dex-invoke-super this "~View;" "drawableStateChanged" "()V")
    (let ((state (dex-invoke-virtual this :self "getDrawableState" "()[I")))
      (when (and
              (dex-if-nez (java-field "progressDrawable"))
              (dex-if-nez (dex-invoke-virtual (java-field "progressDrawable") "~Drawable;" "isStateful" "()Z")))
        (dex-invoke-virtual (java-field "progressDrawable") "~Drawable;" "setState" "([I)Z" state))
      (when (and
              (dex-if-nez (java-field "indeterminateDrawable"))
              (dex-if-nez (dex-invoke-virtual (java-field "indeterminateDrawable") "~Drawable;" "isStateful"
                            "()Z")))
        (dex-invoke-virtual (java-field "indeterminateDrawable") "~Drawable;" "setState" "([I)Z" state))))
  (:method "current" "()~Drawable;" () ()
    (java-return (if (dex-if-nez (java-field "indeterminate"))
                   (java-field "indeterminateDrawable")
                   (java-field "progressDrawable"))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((d (java-self "current" this)))
      (let ((w (if (dex-if-nez d)
                 (dex-invoke-static "~Math;" "max" "(II)I" 0
                   (dex-invoke-virtual d "~Drawable;" "getIntrinsicWidth" "()I"))
                 0)))
        (let ((h (if (dex-if-nez d)
                   (dex-invoke-static "~Math;" "max" "(II)I" 0
                     (dex-invoke-virtual d "~Drawable;" "getIntrinsicHeight" "()I"))
                   0)))
          (setq w (dex-add-int w (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                                   (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
          (setq h (dex-add-int h (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                                   (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
          (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
            (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I"
              (dex-invoke-static "~Math;" "max" "(II)I" w
                (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")) width-measure-spec 0)
            (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I"
              (dex-invoke-static "~Math;" "max" "(II)I" h
                (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")) height-measure-spec 0))))))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected :synchronized)
    (let ((d (java-self "current" this)))
      (when (dex-if-eqz d) (java-return))
      (dex-invoke-virtual d "~Drawable;" "setBounds" "(IIII)V"
        (dex-invoke-virtual this :self "getPaddingLeft" "()I")
        (dex-invoke-virtual this :self "getPaddingTop" "()I")
        (dex-sub-int (dex-invoke-virtual this :self "getWidth" "()I")
          (dex-invoke-virtual this :self "getPaddingRight" "()I"))
        (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
          (dex-invoke-virtual this :self "getPaddingBottom" "()I")))
      (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas)))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~RadioButton;"
  (:super "~CompoundButton;" :access (:public) :source t)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:method "toggle" "()V" () (:public)
    (when (not (dex-if-nez (dex-invoke-virtual this :self "isChecked" "()Z")))
      (dex-invoke-super this "~CompoundButton;" "toggle" "()V")))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~RadioGroup;"
  (:super "~LinearLayout;" :access (:public) :source t)
  (:field "checkedId" "I" (:private))
  (:field "protectFromCheckedChange" "Z" (:private))
  (:field "onCheckedChangeListener" "~RadioGroup$OnCheckedChangeListener;" (:private))
  (:field "childListener" "~CompoundButton$OnCheckedChangeListener;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~LinearLayout;" "<init>" "(~Context;)V" context)
    (java-set-field "checkedId" (dex-sget "~View;" "NO_ID" "I"))
    (java-set-field "childListener"
      (dex-invoke-custom "~CompoundButton$OnCheckedChangeListener;" "onCheckedChanged" "(~CompoundButton;Z)V"
        (:invoke-direct :self "lambda$new$0" "(~CompoundButton;Z)V") this))
    (dex-invoke-virtual this :self "setOrientation" "(I)V" (dex-sget "~LinearLayout;" "VERTICAL" "I")))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~LinearLayout;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "checkedId" (dex-sget "~View;" "NO_ID" "I"))
    (java-set-field "childListener"
      (dex-invoke-custom "~CompoundButton$OnCheckedChangeListener;" "onCheckedChanged" "(~CompoundButton;Z)V"
        (:invoke-direct :self "lambda$new$1" "(~CompoundButton;Z)V") this))
    (when (or
            (dex-if-eqz attrs)
            (dex-if-eqz (dex-invoke-interface attrs "~AttributeSet;" "getAttributeValue"
                          "(~String;~String;)~String;"
                          (dex-const-string "http://schemas.android.com/apk/res/android")
                          (dex-const-string "orientation"))))
      (dex-invoke-virtual this :self "setOrientation" "(I)V" (dex-sget "~LinearLayout;" "VERTICAL" "I"))))
  (:method "onViewAdded" "(~View;)V" (child) (:protected)
    :form
    (let ((b 0))
      (block method
        (dex-invoke-super this "~LinearLayout;" "onViewAdded" "(~View;)V" child)
        (when (not (java-instance b "~RadioButton;" child)) (java-return))
        (when (dex-if-eq (dex-invoke-virtual b "~RadioButton;" "getId" "()I") (dex-sget "~View;" "NO_ID" "I"))
          (dex-invoke-virtual b "~RadioButton;" "setId" "(I)V"
            (dex-invoke-static "~View;" "generateViewId" "()I")))
        (dex-iput-object b "~CompoundButton;" "widgetListener" "~CompoundButton$OnCheckedChangeListener;"
          (java-field "childListener"))
        (when (dex-if-nez (dex-invoke-virtual b "~RadioButton;" "isChecked" "()Z"))
          (progn
            (java-set-field "protectFromCheckedChange" 1)
            (when (dex-if-ne (java-field "checkedId") (dex-sget "~View;" "NO_ID" "I"))
              (java-self "setCheckedStateForView" this (java-field "checkedId") 0))
            (java-set-field "protectFromCheckedChange" 0)
            (java-self "setCheckedId" this (dex-invoke-virtual b "~RadioButton;" "getId" "()I")))))))
  (:method "onViewRemoved" "(~View;)V" (child) (:protected)
    :form
    (let ((b 0))
      (block method
        (when (java-instance b "~RadioButton;" child)
          (dex-iput-object b "~CompoundButton;" "widgetListener" "~CompoundButton$OnCheckedChangeListener;" 0))
        (dex-invoke-super this "~LinearLayout;" "onViewRemoved" "(~View;)V" child))))
  (:method "check" "(I)V" (id) (:public)
    (when (and (dex-if-ne id (dex-sget "~View;" "NO_ID" "I")) (dex-if-eq id (java-field "checkedId")))
      (java-return))
    (when (dex-if-ne (java-field "checkedId") (dex-sget "~View;" "NO_ID" "I"))
      (java-self "setCheckedStateForView" this (java-field "checkedId") 0))
    (when (dex-if-ne id (dex-sget "~View;" "NO_ID" "I")) (java-self "setCheckedStateForView" this id 1))
    (java-self "setCheckedId" this id))
  (:method "clearCheck" "()V" () (:public) (java-self "check" this (dex-sget "~View;" "NO_ID" "I")))
  (:get "getCheckedRadioButtonId" "checkedId")
  (:set "setOnCheckedChangeListener" "onCheckedChangeListener" listener)
  (:method "setCheckedId" "(I)V" (id) (:private)
    (when (dex-if-eq id (java-field "checkedId")) (java-return))
    (java-set-field "checkedId" id)
    (when (dex-if-nez (java-field "onCheckedChangeListener"))
      (dex-invoke-interface (java-field "onCheckedChangeListener") "~RadioGroup$OnCheckedChangeListener;"
        "onCheckedChanged" "(~RadioGroup;I)V" this id)))
  (:method "setCheckedStateForView" "(IZ)V" (view-id checked) (:private)
    :form
    (let ((b 0))
      (block method
        (let ((v (dex-invoke-virtual this :self "findViewById" "(I)~View;" view-id)))
          (when (java-instance b "~RadioButton;" v)
            (let ((old (java-field "protectFromCheckedChange")))
              (java-set-field "protectFromCheckedChange" 1)
              (dex-invoke-virtual b "~RadioButton;" "setChecked" "(Z)V" checked)
              (java-set-field "protectFromCheckedChange" old)))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:method "lambda$new$0" "(~CompoundButton;Z)V" (button is-checked) (:private :synthetic)
    (when (dex-if-nez (java-field "protectFromCheckedChange")) (java-return))
    (java-set-field "protectFromCheckedChange" 1)
    (when (dex-if-ne (java-field "checkedId") (dex-sget "~View;" "NO_ID" "I"))
      (java-self "setCheckedStateForView" this (java-field "checkedId") 0))
    (java-set-field "protectFromCheckedChange" 0)
    (java-self "setCheckedId" this (dex-invoke-virtual button "~CompoundButton;" "getId" "()I")))
  (:method "lambda$new$1" "(~CompoundButton;Z)V" (button is-checked) (:private :synthetic)
    (when (dex-if-nez (java-field "protectFromCheckedChange")) (java-return))
    (java-set-field "protectFromCheckedChange" 1)
    (when (dex-if-ne (java-field "checkedId") (dex-sget "~View;" "NO_ID" "I"))
      (java-self "setCheckedStateForView" this (java-field "checkedId") 0))
    (java-set-field "protectFromCheckedChange" 0)
    (java-self "setCheckedId" this (dex-invoke-virtual button "~CompoundButton;" "getId" "()I"))))
(java-class "~RadioGroup$OnCheckedChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RadioGroup;")
  (:method "onCheckedChanged" "(~RadioGroup;I)V" (group checked-id) (:public :abstract)))
(java-class "~RatingBar;"
  (:super "~AbsSeekBar;" :access (:public) :source t)
  (:field "numStars" "I" (:private))
  (:field "stepSize" "F" (:private))
  (:field "indicator" "Z" (:private))
  (:field "listener" "~RatingBar$OnRatingBarChangeListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~AbsSeekBar;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "numStars" 5)
    (java-set-field "stepSize" (dex-const-float #x3F000000))
    (when (dex-if-nez attrs)
      (let ((ns (dex-const-string "http://schemas.android.com/apk/res/android")))
        (java-set-field "numStars"
          (dex-invoke-static "~Math;" "max" "(II)I" 1
            (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue" "(~String;~String;I)I" ns
              (dex-const-string "numStars") (java-field "numStars"))))
        (let ((step (dex-invoke-interface attrs "~AttributeSet;" "getAttributeFloatValue"
                      "(~String;~String;F)F" ns (dex-const-string "stepSize") (java-field "stepSize"))))
          (when (dex-if-gtz (dex-cmpl-float step (dex-int-to-float 0))) (java-set-field "stepSize" step))
          (java-set-field "indicator"
            (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z" ns
              (dex-const-string "isIndicator") 0)))))
    (dex-invoke-virtual this :self "setMax" "(I)V"
      (dex-invoke-static "~Math;" "round" "(F)I"
        (dex-div-float (dex-int-to-float (java-field "numStars")) (java-field "stepSize"))))
    (when (dex-if-nez attrs)
      (java-self "setRating" this
        (dex-invoke-interface attrs "~AttributeSet;" "getAttributeFloatValue" "(~String;~String;F)F"
          (dex-const-string "http://schemas.android.com/apk/res/android") (dex-const-string "rating")
          (dex-int-to-float 0)))))
  (:set "setOnRatingBarChangeListener" "listener" listener)
  (:get "getOnRatingBarChangeListener" "listener")
  (:method "setIsIndicator" "(Z)V" (is-indicator) (:public)
    (java-set-field "indicator" is-indicator)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" (b2i (not (dex-if-nez is-indicator)))))
  (:get "isIndicator" "indicator")
  (:method "setNumStars" "(I)V" (num-stars) (:public)
    (when (dex-if-lez num-stars) (java-return))
    (let ((rating (java-self "getRating" this)))
      (java-set-field "numStars" num-stars)
      (dex-invoke-virtual this :self "setMax" "(I)V"
        (dex-invoke-static "~Math;" "round" "(F)I"
          (dex-div-float (dex-int-to-float num-stars) (java-field "stepSize"))))
      (java-self "setRating" this rating)
      (dex-invoke-virtual this :self "requestLayout" "()V")))
  (:get "getNumStars" "numStars")
  (:method "setRating" "(F)V" (rating) (:public)
    (dex-invoke-virtual this :self "setProgress" "(I)V"
      (dex-invoke-static "~Math;" "round" "(F)I" (dex-div-float rating (java-field "stepSize")))))
  (:method "getRating" "()F" () (:public)
    (java-return (dex-mul-float (dex-int-to-float (dex-invoke-virtual this :self "getProgress" "()I"))
                   (java-field "stepSize"))))
  (:method "setStepSize" "(F)V" (step-size) (:public)
    (when (dex-if-lez (dex-cmpg-float step-size (dex-int-to-float 0))) (java-return))
    (let ((rating (java-self "getRating" this)))
      (java-set-field "stepSize" step-size)
      (dex-invoke-virtual this :self "setMax" "(I)V"
        (dex-invoke-static "~Math;" "round" "(F)I"
          (dex-div-float (dex-int-to-float (java-field "numStars")) step-size)))
      (java-self "setRating" this rating)))
  (:get "getStepSize" "stepSize")
  (:method "onProgressRefresh" "(Z)V" (from-user) ()
    (when (dex-if-nez (java-field "listener"))
      (dex-invoke-interface (java-field "listener") "~RatingBar$OnRatingBarChangeListener;" "onRatingChanged"
        "(~RatingBar;FZ)V" this (java-self "getRating" this) from-user)))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (event) (:public)
    (java-return (b2i (and
                        (not (dex-if-nez (java-field "indicator")))
                        (dex-if-nez (dex-invoke-super this "~AbsSeekBar;" "onTouchEvent" "(~MotionEvent;)Z"
                                      event))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~RatingBar$OnRatingBarChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RatingBar;")
  (:method "onRatingChanged" "(~RatingBar;FZ)V" (rating-bar rating from-user) (:public :abstract)))
(java-class "~RelativeLayout;"
  (:super "~ViewGroup;" :access (:public) :source t)
  (:consts ("TRUE" -1) ("LEFT_OF" 0) ("RIGHT_OF" 1) ("ABOVE" 2) ("BELOW" 3) ("ALIGN_BASELINE" 4)
    ("ALIGN_LEFT" 5) ("ALIGN_TOP" 6) ("ALIGN_RIGHT" 7) ("ALIGN_BOTTOM" 8) ("ALIGN_PARENT_LEFT" 9)
    ("ALIGN_PARENT_TOP" 10) ("ALIGN_PARENT_RIGHT" 11) ("ALIGN_PARENT_BOTTOM" 12) ("CENTER_IN_PARENT" 13)
    ("CENTER_HORIZONTAL" 14) ("CENTER_VERTICAL" 15) ("START_OF" 16) ("END_OF" 17) ("ALIGN_START" 18)
    ("ALIGN_END" 19) ("ALIGN_PARENT_START" 20) ("ALIGN_PARENT_END" 21))
  (:field "VERB_COUNT" "I" (:private :static :final) 22)
  (:field "UNSET" "I" (:private :static :final) -2147483648)
  (:field "NS" "~String;" (:private :static :final)
    (dex-const-string "http://schemas.android.com/apk/res/android"))
  (:field "RULE_ATTRS" "[~String;" (:private :static :final))
  (:fields "I" (:private) "gravity" "ignoreGravity")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;)V" context)
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "ignoreGravity" (dex-sget "~View;" "NO_ID" "I")))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "ignoreGravity" (dex-sget "~View;" "NO_ID" "I")))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;I)V" context attrs def-style-attr)
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "ignoreGravity" (dex-sget "~View;" "NO_ID" "I")))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~ViewGroup;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "START" "I") (dex-sget "~Gravity;" "TOP" "I")))
    (java-set-field "ignoreGravity" (dex-sget "~View;" "NO_ID" "I")))
  (:method "setGravity" "(I)V" (gravity) (:public)
    (when (dex-if-ne (java-field "gravity") gravity)
      (progn (java-set-field "gravity" gravity) (dex-invoke-virtual this :self "requestLayout" "()V"))))
  (:get "getGravity" "gravity")
  (:method "setHorizontalGravity" "(I)V" (horizontal-gravity) (:public)
    (java-self "setGravity" this
      (dex-or-int
        (dex-and-int (java-field "gravity")
          (dex-not-int (dex-sget "~Gravity;" "RELATIVE_HORIZONTAL_GRAVITY_MASK" "I")))
        (dex-and-int horizontal-gravity (dex-sget "~Gravity;" "RELATIVE_HORIZONTAL_GRAVITY_MASK" "I")))))
  (:method "setVerticalGravity" "(I)V" (vertical-gravity) (:public)
    (java-self "setGravity" this
      (dex-or-int
        (dex-and-int (java-field "gravity") (dex-not-int (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I")))
        (dex-and-int vertical-gravity (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I")))))
  (:set "setIgnoreGravity" "ignoreGravity" view-id)
  (:method "generateDefaultLayoutParams" "()~ViewGroup$LayoutParams;" () (:protected)
    (java-return (java-new "~RelativeLayout$LayoutParams;" "(II)V"
                   (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I")
                   (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I"))))
  (:method "generateLayoutParams" "(~AttributeSet;)~RelativeLayout$LayoutParams;" (attrs) (:public)
    (java-return (java-new "~RelativeLayout$LayoutParams;" "(~Context;~AttributeSet;)V"
                   (dex-invoke-virtual this :self "getContext" "()~Context;") attrs)))
  (:method "generateLayoutParams" "(~ViewGroup$LayoutParams;)~ViewGroup$LayoutParams;" (lp) (:protected)
    :form
    (let ((l 0) (m 0))
      (block method
        (when (java-instance l "~RelativeLayout$LayoutParams;" lp)
          (java-return (java-new "~RelativeLayout$LayoutParams;" "(~RelativeLayout$LayoutParams;)V" l)))
        (when (java-instance m "~ViewGroup$MarginLayoutParams;" lp)
          (java-return (java-new "~RelativeLayout$LayoutParams;" "(~ViewGroup$MarginLayoutParams;)V" m)))
        (java-return (java-new "~RelativeLayout$LayoutParams;" "(~ViewGroup$LayoutParams;)V" lp)))))
  (:method "checkLayoutParams" "(~ViewGroup$LayoutParams;)Z" (p) (:protected)
    (java-return (b2i (dex-if-nez (dex-instance-of p "~RelativeLayout$LayoutParams;")))))
  (:method "shouldDelayChildPressedState" "()Z" () (:public) (java-return 0))
  (:method "sorted" "()~ArrayList;" () (:private)
    (let ((pending (java-new "~ArrayList;" "()V")))
      (let ((out (java-new "~ArrayList;" "()V")))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                      (setq i (dex-add-int i 1)))
            (when (dex-if-ne
                    (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i) "~View;"
                      "getVisibility" "()I") (dex-sget "~View;" "GONE" "I"))
              (dex-invoke-virtual pending "~ArrayList;" "add" "(~Object;)Z"
                (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))))
        (java-loop ((not (dex-if-nez (dex-invoke-virtual pending "~ArrayList;" "isEmpty" "()Z"))))
          (let ((progress 0))
            (let* ((i-2 0))
              (java-loop ((dex-if-lt i-2 (dex-invoke-virtual pending "~ArrayList;" "size" "()I"))
                          (setq i-2 (dex-add-int i-2 1)))
                (let ((lp (dex-check-cast "~RelativeLayout$LayoutParams;"
                            (dex-invoke-virtual
                              (dex-check-cast "~View;" (dex-invoke-virtual pending "~ArrayList;" "get"
                                                         "(I)~Object;" i-2)) "~View;" "getLayoutParams"
                              "()~ViewGroup$LayoutParams;"))))
                  (let ((ready 1))
                    (java-for-each (verb "[I" (java-array "[I" (java-sget "LEFT_OF") (java-sget "RIGHT_OF")
                                                (java-sget "ABOVE") (java-sget "BELOW")
                                                (java-sget "ALIGN_BASELINE") (java-sget "ALIGN_LEFT")
                                                (java-sget "ALIGN_TOP") (java-sget "ALIGN_RIGHT")
                                                (java-sget "ALIGN_BOTTOM")))
                      (let ((id (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule" "(I)I" verb)))
                        (when (dex-if-lez id) (return-from continue))
                        (java-for-each (p "~ArrayList;" pending :as "~View;" :by dex-invoke-virtual)
                          (when (and
                                  (dex-if-eq (dex-invoke-virtual p "~View;" "getId" "()I") id)
                                  (dex-if-ne p (dex-check-cast "~View;" (dex-invoke-virtual pending
                                                                          "~ArrayList;" "get" "(I)~Object;"
                                                                          i-2))))
                            (progn (setq ready 0) (return-from break))))
                        (when (not (dex-if-nez ready)) (return-from break))))
                    (when (dex-if-nez ready)
                      (progn
                        (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z"
                          (dex-check-cast "~View;" (dex-invoke-virtual pending "~ArrayList;" "remove"
                                                     "(I)~Object;" (let* ((%old-13 i-2)
                                                                          (%new-14 (dex-sub-int %old-13 1)))
                                                                     (setq i-2 %new-14)
                                                                     %old-13))))
                        (setq progress 1)))))))
            (when (not (dex-if-nez progress))
              (progn
                (dex-invoke-virtual out "~ArrayList;" "addAll" "(~Collection;)Z" pending)
                (return-from break)))))
        (java-return out))))
  (:method "anchor" "(~RelativeLayout$LayoutParams;I)~RelativeLayout$LayoutParams;" (lp verb) (:private)
    (let ((id (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule" "(I)I" verb)))
      (when (dex-if-lez id) (java-return 0))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                    (setq i (dex-add-int i 1)))
          (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
            (when (and
                    (dex-if-eq (dex-invoke-virtual c "~View;" "getId" "()I") id)
                    (dex-if-ne (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                      (dex-sget "~View;" "GONE" "I")))
              (java-return (dex-check-cast "~RelativeLayout$LayoutParams;"
                             (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;")))))))
      (java-return 0)))
  (:method "spec" "(IIIIIZ)I" (start end dim def-start def-end known) (:private :static)
    (when (and (dex-if-ne start (java-sget "UNSET")) (dex-if-ne end (java-sget "UNSET")))
      (java-return (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I"
                     (dex-invoke-static "~Math;" "max" "(II)I" 0 (dex-sub-int end start))
                     (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
    (when (dex-if-gez dim)
      (java-return (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" dim
                     (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))
    (when (and (not (dex-if-nez known)) (dex-if-eq end (java-sget "UNSET")))
      (java-return (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" 0
                     (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))))
    (let ((avail (dex-invoke-static "~Math;" "max" "(II)I" 0
                   (dex-sub-int (if (dex-if-ne end (java-sget "UNSET")) end def-end)
                     (if (dex-if-ne start (java-sget "UNSET")) start def-start)))))
      (java-return (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" avail
                     (if (dex-if-eq dim (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))
                       (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")
                       (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))))))
  (:method "place" "(II)V" (my-w my-h) (:private)
    (let ((pl (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
      (let ((pt (dex-invoke-virtual this :self "getPaddingTop" "()I")))
        (let ((pr (dex-invoke-virtual this :self "getPaddingRight" "()I")))
          (let ((pb (dex-invoke-virtual this :self "getPaddingBottom" "()I")))
            (java-for-each (c "~ArrayList;" (java-self "sorted" this) :as "~View;" :by dex-invoke-virtual)
              (let ((lp (dex-check-cast "~RelativeLayout$LayoutParams;"
                          (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
                (let ((l (java-sget "UNSET")))
                  (let ((r (java-sget "UNSET")))
                    (let ((t% (java-sget "UNSET")))
                      (let ((b (java-sget "UNSET")))
                        (let ((a 0))
                          (if (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "LEFT_OF"))))
                            (setq r (dex-sub-int
                                      (dex-sub-int (dex-iget a "~RelativeLayout$LayoutParams;" "left" "I")
                                        (dex-iget a "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I")))
                            (when (and
                                    (and
                                      (dex-if-nez (dex-iget-boolean lp "~RelativeLayout$LayoutParams;"
                                                    "alignWithParent" "Z"))
                                      (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;"
                                                    "rule" "(I)I" (java-sget "LEFT_OF"))))
                                    (dex-if-gez my-w))
                              (setq r (dex-sub-int (dex-sub-int my-w pr)
                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I")))))
                          (if (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "RIGHT_OF"))))
                            (setq l (dex-add-int
                                      (dex-add-int (dex-iget a "~RelativeLayout$LayoutParams;" "right" "I")
                                        (dex-iget a "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I")))
                            (when (and
                                    (dex-if-nez (dex-iget-boolean lp "~RelativeLayout$LayoutParams;"
                                                  "alignWithParent" "Z"))
                                    (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule"
                                                  "(I)I" (java-sget "RIGHT_OF"))))
                              (setq l (dex-add-int pl (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                        "leftMargin" "I")))))
                          (when (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "ALIGN_LEFT"))))
                            (setq l (dex-add-int (dex-iget a "~RelativeLayout$LayoutParams;" "left" "I")
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))))
                          (when (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "ALIGN_RIGHT"))))
                            (setq r (dex-sub-int (dex-iget a "~RelativeLayout$LayoutParams;" "right" "I")
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))))
                          (when (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule"
                                              "(I)I" (java-sget "ALIGN_PARENT_LEFT")))
                            (setq l (dex-add-int pl (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin"
                                                      "I"))))
                          (when (and
                                  (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule"
                                                "(I)I" (java-sget "ALIGN_PARENT_RIGHT")))
                                  (dex-if-gez my-w))
                            (setq r (dex-sub-int (dex-sub-int my-w pr)
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))))
                          (if (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "ABOVE"))))
                            (setq b (dex-sub-int
                                      (dex-sub-int (dex-iget a "~RelativeLayout$LayoutParams;" "top" "I")
                                        (dex-iget a "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I")))
                            (when (and
                                    (and
                                      (dex-if-nez (dex-iget-boolean lp "~RelativeLayout$LayoutParams;"
                                                    "alignWithParent" "Z"))
                                      (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;"
                                                    "rule" "(I)I" (java-sget "ABOVE"))))
                                    (dex-if-gez my-h))
                              (setq b (dex-sub-int (dex-sub-int my-h pb)
                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I")))))
                          (if (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "BELOW"))))
                            (setq t% (dex-add-int
                                       (dex-add-int (dex-iget a "~RelativeLayout$LayoutParams;" "bottom" "I")
                                         (dex-iget a "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                                       (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I")))
                            (when (and
                                    (dex-if-nez (dex-iget-boolean lp "~RelativeLayout$LayoutParams;"
                                                  "alignWithParent" "Z"))
                                    (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule"
                                                  "(I)I" (java-sget "BELOW"))))
                              (setq t% (dex-add-int pt (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                         "topMargin" "I")))))
                          (when (or
                                  (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "ALIGN_TOP"))))
                                  (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "ALIGN_BASELINE")))))
                            (setq t% (dex-add-int (dex-iget a "~RelativeLayout$LayoutParams;" "top" "I")
                                       (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))))
                          (when (dex-if-nez (setq a (java-self "anchor" this lp (java-sget "ALIGN_BOTTOM"))))
                            (setq b (dex-sub-int (dex-iget a "~RelativeLayout$LayoutParams;" "bottom" "I")
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))))
                          (when (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule"
                                              "(I)I" (java-sget "ALIGN_PARENT_TOP")))
                            (setq t% (dex-add-int pt (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin"
                                                       "I"))))
                          (when (and
                                  (dex-if-nez (dex-invoke-virtual lp "~RelativeLayout$LayoutParams;" "rule"
                                                "(I)I" (java-sget "ALIGN_PARENT_BOTTOM")))
                                  (dex-if-gez my-h))
                            (setq b (dex-sub-int (dex-sub-int my-h pb)
                                      (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))))
                          (let ((ws (java-static "spec" l r
                                      (dex-iget lp "~ViewGroup$LayoutParams;" "width" "I")
                                      (dex-add-int pl (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                        "leftMargin" "I"))
                                      (dex-sub-int (dex-sub-int my-w pr)
                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                                      (b2i (dex-if-gez my-w)))))
                            (let ((hs (java-static "spec" t% b
                                        (dex-iget lp "~ViewGroup$LayoutParams;" "height" "I")
                                        (dex-add-int pt (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                          "topMargin" "I"))
                                        (dex-sub-int (dex-sub-int my-h pb)
                                          (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                                        (b2i (dex-if-gez my-h)))))
                              (dex-invoke-virtual c "~View;" "measure" "(II)V" ws hs)
                              (let ((w (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")))
                                (let ((h (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")))
                                  (let ((center-h (b2i (or
                                                         (dex-if-nez (dex-invoke-virtual lp
                                                                       "~RelativeLayout$LayoutParams;" "rule"
                                                                       "(I)I" (java-sget "CENTER_IN_PARENT")))
                                                         (dex-if-nez (dex-invoke-virtual lp
                                                                       "~RelativeLayout$LayoutParams;" "rule"
                                                                       "(I)I" (java-sget "CENTER_HORIZONTAL")))))))
                                    (let ((center-v (b2i (or
                                                           (dex-if-nez (dex-invoke-virtual lp
                                                                         "~RelativeLayout$LayoutParams;"
                                                                         "rule" "(I)I" (java-sget
                                                                                         "CENTER_IN_PARENT")))
                                                           (dex-if-nez (dex-invoke-virtual lp
                                                                         "~RelativeLayout$LayoutParams;"
                                                                         "rule" "(I)I" (java-sget
                                                                                         "CENTER_VERTICAL")))))))
                                      (when (and
                                              (dex-if-eq l (java-sget "UNSET"))
                                              (dex-if-eq r (java-sget "UNSET")))
                                        (if (and (dex-if-nez center-h) (dex-if-gez my-w))
                                          (setq l (dex-div-int (dex-sub-int my-w w) 2))
                                          (if (and
                                                (and
                                                  (dex-if-ne (dex-invoke-virtual c "~View;" "getId" "()I")
                                                    (java-field "ignoreGravity"))
                                                  (dex-if-gez my-w))
                                                (dex-if-eq
                                                  (dex-and-int
                                                    (dex-invoke-static "~Gravity;" "getAbsoluteGravity"
                                                      "(II)I" (java-field "gravity")
                                                      (dex-invoke-virtual this :self "getLayoutDirection"
                                                        "()I")) (dex-sget "~Gravity;"
                                                                  "HORIZONTAL_GRAVITY_MASK" "I"))
                                                  (dex-sget "~Gravity;" "RIGHT" "I")))
                                            (setq l (dex-sub-int
                                                      (dex-sub-int (dex-sub-int my-w pr)
                                                        (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                          "rightMargin" "I")) w))
                                            (setq l (dex-add-int pl (dex-iget lp
                                                                      "~ViewGroup$MarginLayoutParams;"
                                                                      "leftMargin" "I"))))))
                                      (if (dex-if-eq l (java-sget "UNSET"))
                                        (setq l (dex-sub-int r w))
                                        (setq r (dex-add-int l w)))
                                      (when (and
                                              (dex-if-eq t% (java-sget "UNSET"))
                                              (dex-if-eq b (java-sget "UNSET")))
                                        (if (and (dex-if-nez center-v) (dex-if-gez my-h))
                                          (setq t% (dex-div-int (dex-sub-int my-h h) 2))
                                          (if (and
                                                (and
                                                  (dex-if-ne (dex-invoke-virtual c "~View;" "getId" "()I")
                                                    (java-field "ignoreGravity"))
                                                  (dex-if-gez my-h))
                                                (dex-if-eq
                                                  (dex-and-int (java-field "gravity")
                                                    (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I"))
                                                  (dex-sget "~Gravity;" "BOTTOM" "I")))
                                            (setq t% (dex-sub-int
                                                       (dex-sub-int (dex-sub-int my-h pb)
                                                         (dex-iget lp "~ViewGroup$MarginLayoutParams;"
                                                           "bottomMargin" "I")) h))
                                            (setq t% (dex-add-int pt (dex-iget lp
                                                                       "~ViewGroup$MarginLayoutParams;"
                                                                       "topMargin" "I"))))))
                                      (if (dex-if-eq t% (java-sget "UNSET"))
                                        (setq t% (dex-sub-int b h))
                                        (setq b (dex-add-int t% h)))
                                      (dex-iput lp "~RelativeLayout$LayoutParams;" "left" "I" l)
                                      (dex-iput lp "~RelativeLayout$LayoutParams;" "right" "I" r)
                                      (dex-iput lp "~RelativeLayout$LayoutParams;" "top" "I" t%)
                                      (dex-iput lp "~RelativeLayout$LayoutParams;" "bottom" "I" b)))))))))))))))))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((wmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" width-measure-spec)))
      (let ((hmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" height-measure-spec)))
        (let ((wsize (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" width-measure-spec)))
          (let ((hsize (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" height-measure-spec)))
            (let ((my-w (if (dex-if-eq wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")) -1 wsize)))
              (let ((my-h (if (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")) -1 hsize)))
                (java-self "place" this my-w my-h)
                (let ((width my-w))
                  (let ((height my-h))
                    (when (or
                            (dex-if-ne wmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                            (dex-if-ne hmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")))
                      (let ((max-r (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
                        (let ((max-b (dex-invoke-virtual this :self "getPaddingTop" "()I")))
                          (let* ((i 0))
                            (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                                        (setq i (dex-add-int i 1)))
                              (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
                                (when (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                                        (dex-sget "~View;" "GONE" "I"))
                                  (return-from continue))
                                (let ((lp (dex-check-cast "~RelativeLayout$LayoutParams;"
                                            (dex-invoke-virtual c "~View;" "getLayoutParams"
                                              "()~ViewGroup$LayoutParams;"))))
                                  (setq max-r (dex-invoke-static "~Math;" "max" "(II)I" max-r
                                                (dex-add-int
                                                  (dex-iget lp "~RelativeLayout$LayoutParams;" "right" "I")
                                                  (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin"
                                                    "I"))))
                                  (setq max-b (dex-invoke-static "~Math;" "max" "(II)I" max-b
                                                (dex-add-int
                                                  (dex-iget lp "~RelativeLayout$LayoutParams;" "bottom" "I")
                                                  (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin"
                                                    "I"))))))))
                          (when (dex-if-ne wmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                            (progn
                              (setq width (dex-invoke-static "~Math;" "max" "(II)I"
                                            (dex-add-int max-r (dex-invoke-virtual this
                                                                 :self "getPaddingRight" "()I"))
                                            (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")))
                              (when (dex-if-eq wmode (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))
                                (setq width (dex-invoke-static "~Math;" "min" "(II)I" width wsize)))))
                          (when (dex-if-ne hmode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))
                            (progn
                              (setq height (dex-invoke-static "~Math;" "max" "(II)I"
                                             (dex-add-int max-b (dex-invoke-virtual this
                                                                  :self "getPaddingBottom" "()I"))
                                             (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
                              (when (dex-if-eq hmode (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))
                                (setq height (dex-invoke-static "~Math;" "min" "(II)I" height hsize)))))
                          (when (or (dex-if-ne width my-w) (dex-if-ne height my-h))
                            (java-self "place" this width height)))))
                    (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V" width height))))))))))
  (:method "onLayout" "(ZIIII)V" (changed l t% r b) (:protected)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                  (setq i (dex-add-int i 1)))
        (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" i)))
          (when (dex-if-eq (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                  (dex-sget "~View;" "GONE" "I"))
            (return-from continue))
          (let ((lp (dex-check-cast "~RelativeLayout$LayoutParams;"
                      (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
            (dex-invoke-virtual c "~View;" "layout" "(IIII)V"
              (dex-iget lp "~RelativeLayout$LayoutParams;" "left" "I")
              (dex-iget lp "~RelativeLayout$LayoutParams;" "top" "I")
              (dex-iget lp "~RelativeLayout$LayoutParams;" "right" "I")
              (dex-iget lp "~RelativeLayout$LayoutParams;" "bottom" "I")))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "generateLayoutParams" "(~AttributeSet;)~ViewGroup$LayoutParams;"
    "(~AttributeSet;)~RelativeLayout$LayoutParams;")
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "RULE_ATTRS" (java-array "[~String;" (dex-const-string "layout_toLeftOf")
                              (dex-const-string "layout_toRightOf") (dex-const-string "layout_above")
                              (dex-const-string "layout_below") (dex-const-string "layout_alignBaseline")
                              (dex-const-string "layout_alignLeft") (dex-const-string "layout_alignTop")
                              (dex-const-string "layout_alignRight") (dex-const-string "layout_alignBottom")
                              (dex-const-string "layout_alignParentLeft")
                              (dex-const-string "layout_alignParentTop")
                              (dex-const-string "layout_alignParentRight")
                              (dex-const-string "layout_alignParentBottom")
                              (dex-const-string "layout_centerInParent")
                              (dex-const-string "layout_centerHorizontal")
                              (dex-const-string "layout_centerVertical") (dex-const-string "layout_toStartOf")
                              (dex-const-string "layout_toEndOf") (dex-const-string "layout_alignStart")
                              (dex-const-string "layout_alignEnd")
                              (dex-const-string "layout_alignParentStart")
                              (dex-const-string "layout_alignParentEnd")))))
(java-class "~RelativeLayout$LayoutParams;"
  (:super "~ViewGroup$MarginLayoutParams;" :access (:public :static) :source t :outer "~RelativeLayout;")
  (:field "rules" "[I" (:private :final))
  (:field "alignWithParent" "Z" (:public))
  (:field "left" "I")
  (:field "top" "I")
  (:field "right" "I")
  (:field "bottom" "I")
  (:method "<init>" "(~Context;~AttributeSet;)V" (c attrs) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~Context;~AttributeSet;)V" c attrs)
    (java-set-field "rules" (dex-new-array "[I" (dex-sget "~RelativeLayout;" "VERB_COUNT" "I")))
    (when (dex-if-eqz attrs) (java-return))
    (let* ((verb 0))
      (java-loop ((dex-if-lt verb (dex-sget "~RelativeLayout;" "VERB_COUNT" "I"))
                  (setq verb (dex-add-int verb 1)))
        (let ((flag (b2i (or
                           (and
                             (dex-if-ge verb (dex-sget "~RelativeLayout;" "ALIGN_PARENT_LEFT" "I"))
                             (dex-if-le verb (dex-sget "~RelativeLayout;" "CENTER_VERTICAL" "I")))
                           (dex-if-ge verb (dex-sget "~RelativeLayout;" "ALIGN_PARENT_START" "I"))))))
          (if (dex-if-nez flag)
            (let* ((%array-3 (java-field "rules")) (%index-4 verb))
              (dex-aput %array-3 %index-4
                (if (dex-if-nez (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue"
                                  "(~String;~String;Z)Z" (dex-sget-object "~RelativeLayout;" "NS" "~String;")
                                  (dex-aget-object
                                    (dex-sget-object "~RelativeLayout;" "RULE_ATTRS" "[~String;") verb) 0))
                  (dex-sget "~RelativeLayout;" "TRUE" "I")
                  0)))
            (let* ((%array-5 (java-field "rules")) (%index-6 verb))
              (dex-aput %array-5 %index-6
                (dex-invoke-interface attrs "~AttributeSet;" "getAttributeResourceValue"
                  "(~String;~String;I)I" (dex-sget-object "~RelativeLayout;" "NS" "~String;")
                  (dex-aget-object (dex-sget-object "~RelativeLayout;" "RULE_ATTRS" "[~String;") verb) 0)))))))
    (java-set-field "alignWithParent"
      (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
        (dex-sget-object "~RelativeLayout;" "NS" "~String;")
        (dex-const-string "layout_alignWithParentIfMissing") 0)))
  (:method "<init>" "(II)V" (w h) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(II)V" w h)
    (java-set-field "rules" (dex-new-array "[I" (dex-sget "~RelativeLayout;" "VERB_COUNT" "I"))))
  (:method "<init>" "(~ViewGroup$LayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$LayoutParams;)V" source)
    (java-set-field "rules" (dex-new-array "[I" (dex-sget "~RelativeLayout;" "VERB_COUNT" "I"))))
  (:method "<init>" "(~ViewGroup$MarginLayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$MarginLayoutParams;)V"
      source)
    (java-set-field "rules" (dex-new-array "[I" (dex-sget "~RelativeLayout;" "VERB_COUNT" "I"))))
  (:method "<init>" "(~RelativeLayout$LayoutParams;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~ViewGroup$MarginLayoutParams;" "<init>" "(~ViewGroup$MarginLayoutParams;)V"
      source)
    (java-set-field "rules" (dex-new-array "[I" (dex-sget "~RelativeLayout;" "VERB_COUNT" "I")))
    (java-set-field "alignWithParent" (dex-iget-boolean source :self "alignWithParent" "Z"))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V"
      (dex-iget-object source :self "rules" "[I") 0 (java-field "rules") 0
      (dex-sget "~RelativeLayout;" "VERB_COUNT" "I")))
  (:method "addRule" "(I)V" (verb) (:public)
    (dex-invoke-virtual this :self "addRule" "(II)V" verb (dex-sget "~RelativeLayout;" "TRUE" "I")))
  (:method "addRule" "(II)V" (verb subject) (:public)
    (let* ((%array-1 (java-field "rules")) (%index-2 verb)) (dex-aput %array-1 %index-2 subject)))
  (:method "removeRule" "(I)V" (verb) (:public)
    (let* ((%array-1 (java-field "rules")) (%index-2 verb)) (dex-aput %array-1 %index-2 0)))
  (:method "getRule" "(I)I" (verb) (:public) (java-return (dex-aget (java-field "rules") verb)))
  (:get "getRules" "rules")
  (:method "getRules" "(I)[I" (layout-direction) (:public) (java-return (java-field "rules")))
  (:method "rule" "(I)I" (verb) ()
    (let ((relative (block switch-1
                      (let ((%switch-2 verb))
                        (tagbody
                          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((5) case-5) ((7) case-6)
                            ((9) case-7) ((11) case-8) (:default case-9))
                          case-3
                          (return-from switch-1 (dex-sget "~RelativeLayout;" "START_OF" "I"))
                          case-4
                          (return-from switch-1 (dex-sget "~RelativeLayout;" "END_OF" "I"))
                          case-5
                          (return-from switch-1 (dex-sget "~RelativeLayout;" "ALIGN_START" "I"))
                          case-6
                          (return-from switch-1 (dex-sget "~RelativeLayout;" "ALIGN_END" "I"))
                          case-7
                          (return-from switch-1 (dex-sget "~RelativeLayout;" "ALIGN_PARENT_START" "I"))
                          case-8
                          (return-from switch-1 (dex-sget "~RelativeLayout;" "ALIGN_PARENT_END" "I"))
                          case-9
                          (return-from switch-1 -1))))))
      (java-return (if (and (dex-if-gez relative) (dex-if-nez (dex-aget (java-field "rules") relative)))
                     (dex-aget (java-field "rules") relative)
                     (dex-aget (java-field "rules") verb))))))
(java-class "~RemoteViews;"
  (:super "~Object;"
    :interfaces ("~Parcelable;" "Landroid/view/LayoutInflater$Filter;" "Ljava/lang/Cloneable;")
    :access (:public) :source t)
  (:field "packageName" "~String;" (:private :final))
  (:field "layoutId" "I" (:private :final))
  (:field "actions" "~ArrayList;" (:private))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~String;I)V" (package-name layout-id) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "actions" (java-new "~ArrayList;" "()V"))
    (java-set-field "packageName" package-name)
    (java-set-field "layoutId" layout-id))
  (:method "<init>" "(~RemoteViews;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "actions" (java-new "~ArrayList;" "()V"))
    (java-set-field "packageName" (dex-iget-object src :self "packageName" "~String;"))
    (java-set-field "layoutId" (dex-iget src :self "layoutId" "I"))
    (java-set-field "actions"
      (java-new "~ArrayList;" "(~Collection;)V" (dex-iget-object src :self "actions" "~ArrayList;"))))
  (:method "<init>" "(~Parcel;)V" (parcel) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "actions" (java-new "~ArrayList;" "()V"))
    (java-set-field "packageName" (dex-invoke-virtual parcel "~Parcel;" "readString" "()~String;"))
    (java-set-field "layoutId" (dex-invoke-virtual parcel "~Parcel;" "readInt" "()I")))
  (:method "setRemoteAdapter" "(I~Intent;)V" (view-id intent) (:public))
  (:method "setRemoteAdapter" "(II~Intent;)V" (app-widget-id view-id intent) (:public))
  (:method "setRemoteAdapter" "(I~RemoteViews$RemoteCollectionItems;)V" (view-id items) (:public))
  (:method "setEmptyView" "(II)V" (view-id empty-view-id) (:public))
  (:method "setPendingIntentTemplate" "(I~PendingIntent;)V" (view-id pending-intent-template) (:public))
  (:method "setOnClickFillInIntent" "(I~Intent;)V" (view-id fill-in-intent) (:public))
  (:get "getPackage" "packageName")
  (:get "getLayoutId" "layoutId")
  (:method "clone" "()~RemoteViews;" () (:public) (java-return (java-new :self "(~RemoteViews;)V" this)))
  (:method "add" "(I~Consumer;)V" (view-id action) (:private)
    (dex-invoke-virtual (java-field "actions") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-custom "~RemoteViews$Action;" "apply" "(~View;~Context;)V"
        (:invoke-static :self "lambda$add$0" "(I~Consumer;~View;~Context;)V") view-id action)))
  (:method "reflect" "(I~String;~Class;~Object;)V" (view-id method-name type value) (:private)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$reflect$1" "(~String;~Class;~Object;~View;)V") method-name type value)))
  (:method "addView" "(I~RemoteViews;)V" (view-id nested-view) (:public)
    (dex-invoke-virtual (java-field "actions") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-custom "~RemoteViews$Action;" "apply" "(~View;~Context;)V"
        (:invoke-static :self "lambda$addView$2" "(I~RemoteViews;~View;~Context;)V") view-id nested-view)))
  (:method "removeAllViews" "(I)V" (view-id) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$removeAllViews$3" "(~View;)V"))))
  (:method "setViewVisibility" "(II)V" (view-id visibility) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setViewVisibility$4" "(I~View;)V") visibility)))
  (:method "setViewPadding" "(IIIII)V" (view-id left top right bottom) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setViewPadding$5" "(IIII~View;)V") left top right bottom)))
  (:method "setContentDescription" "(I~CharSequence;)V" (view-id content-description) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setContentDescription$6" "(~CharSequence;~View;)V") content-description)))
  (:method "setTextViewText" "(I~CharSequence;)V" (view-id text) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setTextViewText$7" "(~CharSequence;~View;)V") text)))
  (:method "setTextViewTextSize" "(IIF)V" (view-id units size) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setTextViewTextSize$8" "(IF~View;)V") units size)))
  (:method "setTextColor" "(II)V" (view-id color) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setTextColor$9" "(I~View;)V") color)))
  (:method "setImageViewResource" "(II)V" (view-id src-id) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setImageViewResource$10" "(I~View;)V") src-id)))
  (:method "setImageViewBitmap" "(I~Bitmap;)V" (view-id bitmap) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setImageViewBitmap$11" "(~Bitmap;~View;)V") bitmap)))
  (:method "setImageViewUri" "(I~Uri;)V" (view-id uri) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setImageViewUri$12" "(~Uri;~View;)V") uri)))
  (:method "setOnClickPendingIntent" "(I~PendingIntent;)V" (view-id pending-intent) (:public)
    (java-self "add" this view-id
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setOnClickPendingIntent$13" "(~PendingIntent;~View;)V") pending-intent)))
  (:method "setChronometerCountDown" "(IZ)V" (view-id is-count-down) (:public)
    (java-self "reflect" this view-id (dex-const-string "setCountDown") (dex-const-class "Z")
      (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" is-count-down)))
  (:method "setBoolean" "(I~String;Z)V" (view-id method-name value) (:public)
    (java-self "reflect" this view-id method-name (dex-const-class "Z")
      (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" value)))
  (:method "setInt" "(I~String;I)V" (view-id method-name value) (:public)
    (java-self "reflect" this view-id method-name (dex-const-class "I")
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" value)))
  (:method "setLong" "(I~String;J)V" (view-id method-name value) (:public)
    (java-self "reflect" this view-id method-name (dex-const-class "J")
      (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" value)))
  (:method "setFloat" "(I~String;F)V" (view-id method-name value) (:public)
    (java-self "reflect" this view-id method-name (dex-const-class "F")
      (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" value)))
  (:method "setString" "(I~String;~String;)V" (view-id method-name value) (:public)
    (java-self "reflect" this view-id method-name (dex-const-class "~String;") value))
  (:method "setCharSequence" "(I~String;~CharSequence;)V" (view-id method-name value) (:public)
    (java-self "reflect" this view-id method-name (dex-const-class "~CharSequence;") value))
  (:method "apply" "(~Context;~ViewGroup;)~View;" (context parent) (:public)
    (let ((v (dex-invoke-virtual
               (dex-invoke-static "~LayoutInflater;" "from" "(~Context;)~LayoutInflater;" context)
               "~LayoutInflater;" "inflate" "(I~ViewGroup;Z)~View;" (java-field "layoutId") parent 0)))
      (java-self "reapply" this context v)
      (java-return v)))
  (:method "reapply" "(~Context;~View;)V" (context v) (:public)
    (java-for-each (a "~ArrayList;" (java-field "actions") :as "~RemoteViews$Action;" :by dex-invoke-virtual)
      (dex-invoke-interface a "~RemoteViews$Action;" "apply" "(~View;~Context;)V" v context)))
  (:method "onLoadClass" "(~Class;)Z" (clazz) (:public) (java-return 1))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "packageName"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "layoutId")))
  (:bridge "clone" "()~Object;" "()~RemoteViews;")
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~RemoteViews$1;" "()V")))
  (:method "lambda$add$0" "(I~Consumer;~View;~Context;)V" (view-id action root context)
      (:private :static :synthetic)
    (let ((v (dex-invoke-virtual root "~View;" "findViewById" "(I)~View;" view-id)))
      (when (dex-if-nez v) (dex-invoke-interface action "~Consumer;" "accept" "(~Object;)V" v))))
  (:method "lambda$reflect$1" "(~String;~Class;~Object;~View;)V" (method-name type value v)
      (:private :static :synthetic)
    (dex-try
      (let ((m (dex-invoke-virtual (dex-invoke-virtual v "~View;" "getClass" "()~Class;") "~Class;"
                 "getMethod" "(~String;[~Class;)~Method;" method-name (java-array "[~Class;" type))))
        (dex-invoke-virtual m "~Method;" "invoke" "(~Object;[~Object;)~Object;" v
          (java-array "[~Object;" value)))
      (:catch ("Ljava/lang/ReflectiveOperationException;") e
        (dex-throw (java-new "Landroid/widget/RemoteViews$ActionException;" "(~Exception;)V" e)))))
  (:method "lambda$addView$2" "(I~RemoteViews;~View;~Context;)V" (view-id nested-view root context)
      (:private :static :synthetic)
    :form
    (let ((g 0))
      (block method
        (let ((v (dex-invoke-virtual root "~View;" "findViewById" "(I)~View;" view-id)))
          (when (java-instance g "~ViewGroup;" v)
            (dex-invoke-virtual g "~ViewGroup;" "addView" "(~View;)V"
              (java-self "apply" nested-view context g)))))))
  (:method "lambda$removeAllViews$3" "(~View;)V" (v) (:private :static :synthetic)
    :form
    (let ((g 0))
      (block method
        (when (java-instance g "~ViewGroup;" v) (dex-invoke-virtual g "~ViewGroup;" "removeAllViews" "()V")))))
  (:method "lambda$setViewVisibility$4" "(I~View;)V" (visibility v) (:private :static :synthetic)
    (dex-invoke-virtual v "~View;" "setVisibility" "(I)V" visibility))
  (:method "lambda$setViewPadding$5" "(IIII~View;)V" (left top right bottom v) (:private :static :synthetic)
    (dex-invoke-virtual v "~View;" "setPadding" "(IIII)V" left top right bottom))
  (:method "lambda$setContentDescription$6" "(~CharSequence;~View;)V" (content-description v)
      (:private :static :synthetic)
    (dex-invoke-virtual v "~View;" "setContentDescription" "(~CharSequence;)V" content-description))
  (:method "lambda$setTextViewText$7" "(~CharSequence;~View;)V" (text v) (:private :static :synthetic)
    :form
    (let ((t% 0))
      (block method
        (when (java-instance t% "~TextView;" v)
          (dex-invoke-virtual t% "~TextView;" "setText" "(~CharSequence;)V" text)))))
  (:method "lambda$setTextViewTextSize$8" "(IF~View;)V" (units size v) (:private :static :synthetic)
    :form
    (let ((t% 0))
      (block method
        (when (java-instance t% "~TextView;" v)
          (dex-invoke-virtual t% "~TextView;" "setTextSize" "(IF)V" units size)))))
  (:method "lambda$setTextColor$9" "(I~View;)V" (color v) (:private :static :synthetic)
    :form
    (let ((t% 0))
      (block method
        (when (java-instance t% "~TextView;" v)
          (dex-invoke-virtual t% "~TextView;" "setTextColor" "(I)V" color)))))
  (:method "lambda$setImageViewResource$10" "(I~View;)V" (src-id v) (:private :static :synthetic)
    :form
    (let ((i 0))
      (block method
        (when (java-instance i "~ImageView;" v)
          (dex-invoke-virtual i "~ImageView;" "setImageResource" "(I)V" src-id)))))
  (:method "lambda$setImageViewBitmap$11" "(~Bitmap;~View;)V" (bitmap v) (:private :static :synthetic)
    :form
    (let ((i 0))
      (block method
        (when (java-instance i "~ImageView;" v)
          (dex-invoke-virtual i "~ImageView;" "setImageBitmap" "(~Bitmap;)V" bitmap)))))
  (:method "lambda$setImageViewUri$12" "(~Uri;~View;)V" (uri v) (:private :static :synthetic)
    :form
    (let ((i 0))
      (block method
        (when (java-instance i "~ImageView;" v)
          (dex-invoke-virtual i "~ImageView;" "setImageURI" "(~Uri;)V" uri)))))
  (:method "lambda$static$14" "(~PendingIntent;~View;)V" (pending-intent clicked)
      (:private :static :synthetic)
    (dex-try
      (dex-invoke-virtual pending-intent "~PendingIntent;" "send" "()V")
      (:catch ("Landroid/app/PendingIntent$CanceledException;") e
        (dex-invoke-static "~Log;" "w" "(~String;~String;~Throwable;)I" (dex-const-string "RemoteViews")
          (dex-const-string "Cannot send pending intent: ") e))))
  (:method "lambda$setOnClickPendingIntent$13" "(~PendingIntent;~View;)V" (pending-intent v)
      (:private :static :synthetic)
    (dex-invoke-virtual v "~View;" "setOnClickListener" "(~View$OnClickListener;)V"
      (if (dex-if-eqz pending-intent)
        0
        (dex-invoke-custom "~View$OnClickListener;" "onClick" "(~View;)V"
          (:invoke-static :self "lambda$static$14" "(~PendingIntent;~View;)V") pending-intent)))))
(java-class "~RemoteViews$Action;"
  (:super "~Object;" :access (:private :static :abstract :interface) :source t :outer "~RemoteViews;")
  (:method "apply" "(~View;~Context;)V" (root context) (:public :abstract)))
(java-class "Landroid/widget/RemoteViews$ActionException;"
  (:super "~RuntimeException;" :access (:public :static) :source t :outer "~RemoteViews;")
  (:method "<init>" "(~Exception;)V" (ex) (:public :constructor)
    (dex-invoke-direct this "~RuntimeException;" "<init>" "(~Throwable;)V" ex))
  (:super-init "(~String;)V" (message)))
(java-class "~RemoteViews$RemoteCollectionItems;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :static :final) :source t
    :outer "~RemoteViews;")
  (:field "ids" "[J" (:private :final))
  (:field "views" "[~RemoteViews;" (:private :final))
  (:field "stableIds" "Z" (:private :final))
  (:field "viewTypeCount" "I" (:private :final))
  (:method "<init>" "([J[~RemoteViews;ZI)V" (ids views stable-ids view-type-count) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "ids" ids)
    (java-set-field "views" views)
    (java-set-field "stableIds" stable-ids)
    (java-set-field "viewTypeCount" view-type-count))
  (:method "getItemCount" "()I" () (:public) (java-return (dex-array-length (java-field "ids"))))
  (:method "getItemId" "(I)J" (position) (:public) (java-return (dex-aget-wide (java-field "ids") position)))
  (:method "getItemView" "(I)~RemoteViews;" (position) (:public)
    (java-return (dex-aget-object (java-field "views") position)))
  (:get "hasStableIds" "stableIds")
  (:get "getViewTypeCount" "viewTypeCount")
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this)))
(java-class "~RemoteViews$RemoteCollectionItems$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~RemoteViews$RemoteCollectionItems;")
  (:fields "~ArrayList;" (:private :final) "ids" "views")
  (:field "stableIds" "Z" (:private))
  (:field "viewTypeCount" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "ids" (java-new "~ArrayList;" "()V"))
    (java-set-field "views" (java-new "~ArrayList;" "()V")))
  (:method "addItem" "(J~RemoteViews;)~RemoteViews$RemoteCollectionItems$Builder;" (id view) (:public)
    (when (dex-if-eqz view)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "view must not be null"))))
    (dex-invoke-virtual (java-field "ids") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" id))
    (dex-invoke-virtual (java-field "views") "~ArrayList;" "add" "(~Object;)Z" view)
    (java-return this))
  (:method "setHasStableIds" "(Z)~RemoteViews$RemoteCollectionItems$Builder;" (has-stable-ids) (:public)
    (java-set-field "stableIds" has-stable-ids)
    (java-return this))
  (:method "setViewTypeCount" "(I)~RemoteViews$RemoteCollectionItems$Builder;" (view-type-count) (:public)
    (java-set-field "viewTypeCount" view-type-count)
    (java-return this))
  (:method "build" "()~RemoteViews$RemoteCollectionItems;" () (:public)
    (let ((a (dex-new-array "[J" (dex-invoke-virtual (java-field "ids") "~ArrayList;" "size" "()I"))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length a)) (setq i (dex-add-int i 1)))
          (let* ((%array-3 a) (%index-4 i))
            (dex-aput-wide %array-3 %index-4
              (dex-invoke-virtual
                (dex-check-cast "~Long;" (dex-invoke-virtual (java-field "ids") "~ArrayList;" "get"
                                           "(I)~Object;" i)) "~Long;" "longValue" "()J")))))
      (java-return (java-new "~RemoteViews$RemoteCollectionItems;" "([J[~RemoteViews;ZI)V" a
                     (dex-check-cast "[~RemoteViews;"
                       (dex-invoke-virtual (java-field "views") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                         (dex-new-array "[~RemoteViews;" 0))) (java-field "stableIds")
                     (java-field "viewTypeCount"))))))
(java-class "~RemoteViews$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~RemoteViews;" (parcel) (:public)
    (java-return (java-new "~RemoteViews;" "(~Parcel;)V" parcel)))
  (:method "newArray" "(I)[~RemoteViews;" (size) (:public)
    (java-return (dex-new-array "[~RemoteViews;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~RemoteViews;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~RemoteViews;"))
(java-class "~RemoteViewsService;"
  (:super "~Service;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "onGetViewFactory" "(~Intent;)Landroid/widget/RemoteViewsService$RemoteViewsFactory;" (intent)
      (:public :abstract))
  (:method "onBind" "(~Intent;)~IBinder;" (intent) (:public) (java-return 0)))
(java-class "Landroid/widget/RemoteViewsService$RemoteViewsFactory;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RemoteViewsService;")
  (:method "onCreate" "()V" () (:public :abstract))
  (:method "onDataSetChanged" "()V" () (:public :abstract))
  (:method "onDestroy" "()V" () (:public :abstract))
  (:method "getCount" "()I" () (:public :abstract))
  (:method "getViewAt" "(I)~RemoteViews;" (position) (:public :abstract))
  (:method "getLoadingView" "()~RemoteViews;" () (:public :abstract))
  (:method "getViewTypeCount" "()I" () (:public :abstract))
  (:method "getItemId" "(I)J" (position) (:public :abstract))
  (:method "hasStableIds" "()Z" () (:public :abstract)))
(java-class "~ResourceCursorAdapter;"
  (:super "~CursorAdapter;" :access (:public :abstract) :source t)
  (:fields "I" (:private) "layout" "dropDownLayout")
  (:field "inflater" "~LayoutInflater;" (:private :final))
  (:method "<init>" "(~Context;I~Cursor;)V" (context layout c) (:public :constructor)
    (dex-invoke-direct this "~CursorAdapter;" "<init>" "(~Context;~Cursor;)V" context c)
    (java-set-field "inflater"
      (dex-invoke-static "~LayoutInflater;" "from" "(~Context;)~LayoutInflater;" context))
    (java-set-field "layout" (let ((%value-1 layout)) (java-set-field "dropDownLayout" %value-1) %value-1)))
  (:method "<init>" "(~Context;I~Cursor;Z)V" (context layout c auto-requery) (:public :constructor)
    (dex-invoke-direct this "~CursorAdapter;" "<init>" "(~Context;~Cursor;Z)V" context c auto-requery)
    (java-set-field "inflater"
      (dex-invoke-static "~LayoutInflater;" "from" "(~Context;)~LayoutInflater;" context))
    (java-set-field "layout" (let ((%value-1 layout)) (java-set-field "dropDownLayout" %value-1) %value-1)))
  (:method "<init>" "(~Context;I~Cursor;I)V" (context layout c flags) (:public :constructor)
    (dex-invoke-direct this "~CursorAdapter;" "<init>" "(~Context;~Cursor;I)V" context c flags)
    (java-set-field "inflater"
      (dex-invoke-static "~LayoutInflater;" "from" "(~Context;)~LayoutInflater;" context))
    (java-set-field "layout" (let ((%value-1 layout)) (java-set-field "dropDownLayout" %value-1) %value-1)))
  (:method "newView" "(~Context;~Cursor;~ViewGroup;)~View;" (context cursor parent) (:public)
    (java-return (dex-invoke-virtual (java-field "inflater") "~LayoutInflater;" "inflate"
                   "(I~ViewGroup;Z)~View;" (java-field "layout") parent 0)))
  (:method "newDropDownView" "(~Context;~Cursor;~ViewGroup;)~View;" (context cursor parent) (:public)
    (java-return (dex-invoke-virtual (java-field "inflater") "~LayoutInflater;" "inflate"
                   "(I~ViewGroup;Z)~View;" (java-field "dropDownLayout") parent 0)))
  (:set "setViewResource" "layout" layout)
  (:set "setDropDownViewResource" "dropDownLayout" drop-down-layout))
(java-class "~ScrollAxis;"
  (:super "~Object;" :access (:final) :source t)
  (:field "SCROLL" "I" (:private :static :final) 0)
  (:field "FLING" "I" (:private :static :final) 1)
  (:field "start" "I")
  (:field "fin" "I")
  (:field "curr" "I")
  (:field "duration" "I")
  (:field "finished" "Z")
  (:field "kind" "I" (:private))
  (:field "startTime" "J" (:private))
  (:fields "F" (:private) "speed" "decel")
  (:field "sign" "I" (:private))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "finished" 1))
  (:method "startScroll" "(IIIJ)V" (start distance duration now) ()
    (java-set-field "kind" (java-sget "SCROLL"))
    (java-set-field "start" (let ((%value-1 start)) (java-set-field "curr" %value-1) %value-1))
    (java-set-field "fin" (dex-add-int start distance))
    (java-set-field "duration" (dex-invoke-static "~Math;" "max" "(II)I" 0 duration))
    (java-set-field "startTime" now)
    (java-set-field "finished" 0))
  (:method "fling" "(IIIIFJ)V" (start velocity min max deceleration now) ()
    (java-set-field "kind" (java-sget "FLING"))
    (java-set-field "start" (let ((%value-1 start)) (java-set-field "curr" %value-1) %value-1))
    (java-set-field "startTime" now)
    (java-set-field "sign" (if (dex-if-ltz velocity) -1 1))
    (java-set-field "speed" (dex-int-to-float (dex-invoke-static "~Math;" "abs" "(I)I" velocity)))
    (java-set-field "decel" deceleration)
    (let ((distance (dex-div-double
                      (dex-float-to-double (dex-mul-float (java-field "speed") (java-field "speed")))
                      (dex-mul-double (dex-const-double #x4000000000000000)
                        (dex-float-to-double (java-field "decel"))))))
      (let ((target (dex-add-long (dex-int-to-long start)
                      (dex-mul-long (dex-int-to-long (java-field "sign"))
                        (dex-invoke-static "~Math;" "round" "(D)J" distance)))))
        (java-set-field "fin" (dex-long-to-int (dex-invoke-static "~Math;" "max" "(JJ)J" (dex-int-to-long min)
                                                 (dex-invoke-static "~Math;" "min" "(JJ)J"
                                                   (dex-int-to-long max) target))))
        (let ((d (dex-int-to-double (dex-invoke-static "~Math;" "abs" "(I)I"
                                      (dex-sub-int (java-field "fin") start)))))
          (let ((t% (if (dex-if-gtz (dex-cmpl-float (java-field "speed") (dex-int-to-float 0)))
                      (dex-div-double
                        (dex-sub-double (dex-float-to-double (java-field "speed"))
                          (dex-invoke-static "~Math;" "sqrt" "(D)D"
                            (dex-invoke-static "~Math;" "max" "(DD)D" (dex-int-to-double 0)
                              (dex-sub-double
                                (dex-float-to-double (dex-mul-float (java-field "speed") (java-field "speed")))
                                (dex-mul-double
                                  (dex-float-to-double (dex-mul-float (dex-int-to-float 2)
                                                         (java-field "decel"))) d)))))
                        (dex-float-to-double (java-field "decel")))
                      (dex-int-to-double 0))))
            (java-set-field "duration"
              (dex-long-to-int (dex-invoke-static "~Math;" "round" "(D)J"
                                 (dex-mul-double t% (dex-int-to-double 1000)))))
            (java-set-field "finished"
              (b2i (and (dex-if-eqz (java-field "duration")) (dex-if-eq (java-field "fin") start)))))))))
  (:method "update" "(J~Interpolator;)Z" (now interpolator) ()
    (when (dex-if-nez (java-field "finished")) (java-return 0))
    (let ((t% (dex-sub-long now (java-field "startTime"))))
      (when (dex-if-gez (dex-cmp-long t% (dex-int-to-long (java-field "duration"))))
        (progn (java-set-field "curr" (java-field "fin")) (java-set-field "finished" 1) (java-return 1)))
      (if (dex-if-eq (java-field "kind") (java-sget "SCROLL"))
        (let ((x (dex-div-float (dex-long-to-float t%) (dex-int-to-float (java-field "duration")))))
          (let ((f (if (dex-if-nez interpolator)
                     (dex-invoke-interface interpolator "~Interpolator;" "getInterpolation" "(F)F" x)
                     (dex-sub-float (dex-int-to-float 1)
                       (dex-mul-float
                         (dex-mul-float (dex-sub-float (dex-int-to-float 1) x)
                           (dex-sub-float (dex-int-to-float 1) x)) (dex-sub-float (dex-int-to-float 1) x))))))
            (java-set-field "curr" (dex-add-int (java-field "start")
                                     (dex-invoke-static "~Math;" "round" "(F)I"
                                       (dex-mul-float f (dex-int-to-float (dex-sub-int (java-field "fin")
                                                                            (java-field "start")))))))))
        (let ((s (dex-div-double (dex-long-to-double t%) (dex-const-double #x408F400000000000))))
          (java-set-field "curr" (dex-add-int (java-field "start")
                                   (dex-mul-int (java-field "sign")
                                     (dex-long-to-int (dex-invoke-static "~Math;" "round" "(D)J"
                                                        (dex-sub-double
                                                          (dex-mul-double
                                                            (dex-float-to-double (java-field "speed")) s)
                                                          (dex-div-double
                                                            (dex-mul-double
                                                              (dex-mul-double
                                                                (dex-float-to-double (java-field "decel")) s)
                                                              s) (dex-int-to-double 2))))))))))
      (java-return 1)))
  (:method "velocity" "(J)F" (now) ()
    (when (dex-if-nez (java-field "finished")) (java-return (dex-int-to-float 0)))
    (when (dex-if-eq (java-field "kind") (java-sget "FLING"))
      (java-return (dex-mul-float (dex-int-to-float (java-field "sign"))
                     (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                       (dex-sub-float (java-field "speed")
                         (dex-div-float
                           (dex-mul-float (java-field "decel")
                             (dex-long-to-float (dex-sub-long now (java-field "startTime"))))
                           (dex-const-float #x447A0000)))))))
    (java-return (if (dex-if-gtz (java-field "duration"))
                   (dex-div-float
                     (dex-mul-float (dex-int-to-float (dex-sub-int (java-field "fin") (java-field "start")))
                       (dex-const-float #x447A0000)) (dex-int-to-float (java-field "duration")))
                   (dex-int-to-float 0))))
  (:method "abort" "()V" () () (java-set-field "curr" (java-field "fin")) (java-set-field "finished" 1))
  (:method "elapsed" "(J)I" (now) ()
    (java-return (dex-long-to-int (dex-sub-long now (java-field "startTime")))))
  (:method "extend" "(IJ)V" (extend now) ()
    (java-set-field "duration" (dex-add-int (java-self "elapsed" this now) extend))
    (java-set-field "finished" 0))
  (:method "setFinal" "(I)V" (new-final) () (java-set-field "fin" new-final) (java-set-field "finished" 0)))
(java-class "~ScrollDrag;"
  (:super "~Object;" :access (:final) :source t)
  (:field "view" "~View;" (:private :final))
  (:field "target" "~ScrollDrag$Target;" (:private :final))
  (:field "vertical" "Z" (:private :final))
  (:field "scroller" "~OverScroller;" (:final))
  (:fields "I" (:private :final) "slop" "minFling" "maxFling")
  (:field "dragging" "Z" (:private))
  (:fields "F" (:private) "down" "last" "velocity")
  (:field "lastTime" "J" (:private))
  (:field "step" "~Runnable;" (:private :final))
  (:method "<init>" "(~View;~ScrollDrag$Target;Z)V" (view target vertical) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "step" (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-virtual :self "step" "()V")
                             this))
    (java-set-field "view" view)
    (java-set-field "target" target)
    (java-set-field "vertical" vertical)
    (java-set-field "scroller"
      (java-new "~OverScroller;" "(~Context;)V" (dex-invoke-virtual view "~View;" "getContext" "()~Context;")))
    (let ((vc (dex-invoke-static "~ViewConfiguration;" "get" "(~Context;)~ViewConfiguration;"
                (dex-invoke-virtual view "~View;" "getContext" "()~Context;"))))
      (java-set-field "slop" (dex-invoke-virtual vc "~ViewConfiguration;" "getScaledTouchSlop" "()I"))
      (java-set-field "minFling"
        (dex-invoke-virtual vc "~ViewConfiguration;" "getScaledMinimumFlingVelocity" "()I"))
      (java-set-field "maxFling"
        (dex-invoke-virtual vc "~ViewConfiguration;" "getScaledMaximumFlingVelocity" "()I"))))
  (:method "pos" "(~MotionEvent;)F" (ev) (:private)
    (java-return (if (dex-if-nez (java-field "vertical"))
                   (dex-invoke-virtual ev "~MotionEvent;" "getY" "()F")
                   (dex-invoke-virtual ev "~MotionEvent;" "getX" "()F"))))
  (:method "begin" "(~MotionEvent;)V" (ev) (:private)
    (java-set-field "down" (let ((%value-1 (java-self "pos" this ev)))
                             (java-set-field "last" %value-1)
                             %value-1))
    (java-set-field "lastTime" (dex-invoke-virtual ev "~MotionEvent;" "getEventTime" "()J"))
    (java-set-field "velocity" (dex-int-to-float 0))
    (java-set-field "dragging"
      (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "isFinished" "()Z")))))
    (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "abortAnimation" "()V"))
  (:method "startDrag" "(~MotionEvent;)Z" (ev) (:private)
    (when (and
            (and
              (not (dex-if-nez (java-field "dragging")))
              (dex-if-gtz (dex-cmpl-float
                            (dex-invoke-static "~Math;" "abs" "(F)F"
                              (dex-sub-float (java-self "pos" this ev) (java-field "down")))
                            (dex-int-to-float (java-field "slop")))))
            (dex-if-gtz (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "range" "()I")))
      (progn
        (java-set-field "dragging" 1)
        (java-set-field "last" (java-self "pos" this ev))
        (when (dex-if-nez (dex-invoke-virtual (java-field "view") "~View;" "getParent" "()~ViewParent;"))
          (dex-invoke-interface (dex-invoke-virtual (java-field "view") "~View;" "getParent" "()~ViewParent;")
            "~ViewParent;" "requestDisallowInterceptTouchEvent" "(Z)V" 1))))
    (java-return (java-field "dragging")))
  (:method "intercept" "(~MotionEvent;)Z" (ev) ()
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual ev "~MotionEvent;" "getActionMasked" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((2) case-4) ((1) case-5) ((3) case-6) (:default case-7))
          case-3
          (java-self "begin" this ev)
          (java-return (java-field "dragging"))
          case-4
          (java-return (java-self "startDrag" this ev))
          case-5
          case-6
          (java-set-field "dragging" 0)
          (java-return 0)
          case-7
          (java-return (java-field "dragging"))))))
  (:method "touch" "(~MotionEvent;)Z" (ev) ()
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual ev "~MotionEvent;" "getActionMasked" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((2) case-4) ((1) case-5) ((3) case-6) (:default case-7))
          case-3
          (java-self "begin" this ev)
          (java-return 1)
          case-4
          (when (not (dex-if-nez (java-self "startDrag" this ev))) (java-return 1))
          (let ((p (java-self "pos" this ev)))
            (let ((delta (dex-sub-float (java-field "last") p)))
              (let ((dt (dex-sub-long (dex-invoke-virtual ev "~MotionEvent;" "getEventTime" "()J")
                          (java-field "lastTime"))))
                (when (dex-if-gtz (dex-cmp-long dt (dex-int-to-long 0)))
                  (java-set-field "velocity"
                    (dex-add-float
                      (dex-mul-float (dex-const-float #x3F19999A)
                        (dex-div-float (dex-mul-float delta (dex-const-float #x447A0000))
                          (dex-long-to-float dt)))
                      (dex-mul-float (dex-const-float #x3ECCCCCD) (java-field "velocity")))))
                (java-set-field "lastTime" (dex-invoke-virtual ev "~MotionEvent;" "getEventTime" "()J"))
                (let ((whole (dex-float-to-int delta)))
                  (when (dex-if-nez whole)
                    (progn
                      (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "scrollToPosition"
                        "(I)V" (dex-add-int
                                 (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "position"
                                   "()I") whole))
                      (java-set-field "last" (dex-sub-float (java-field "last") (dex-int-to-float whole)))))
                  (java-return 1)))))
          case-5
          (when (and
                  (dex-if-nez (java-field "dragging"))
                  (dex-if-gtz (dex-cmpl-float
                                (dex-invoke-static "~Math;" "abs" "(F)F" (java-field "velocity"))
                                (dex-int-to-float (java-field "minFling")))))
            (java-self "fling" this (dex-float-to-int (dex-invoke-static "~Math;" "max" "(FF)F"
                                                        (dex-int-to-float (dex-neg-int (java-field "maxFling")))
                                                        (dex-invoke-static "~Math;" "min" "(FF)F"
                                                          (dex-int-to-float (java-field "maxFling"))
                                                          (java-field "velocity"))))))
          (java-set-field "dragging" 0)
          (java-return 1)
          case-6
          (java-set-field "dragging" 0)
          (java-return 1)
          case-7
          (java-return 1)))))
  (:method "fling" "(I)V" (velocity) ()
    (let ((range (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "range" "()I")))
      (when (dex-if-lez range) (java-return))
      (if (dex-if-nez (java-field "vertical"))
        (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "fling" "(IIIIIIII)V" 0
          (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "position" "()I") 0 velocity 0 0 0
          range)
        (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "fling" "(IIIIIIII)V"
          (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "position" "()I") 0 velocity 0 0
          range 0 0))
      (dex-invoke-virtual (java-field "view") "~View;" "postOnAnimation" "(~Runnable;)V" (java-field "step"))))
  (:method "smoothScrollBy" "(I)V" (delta) ()
    (let ((from (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "position" "()I")))
      (let ((to (dex-invoke-static "~Math;" "max" "(II)I" 0
                  (dex-invoke-static "~Math;" "min" "(II)I"
                    (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "range" "()I")
                    (dex-add-int from delta)))))
        (when (dex-if-eq to from) (java-return))
        (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "abortAnimation" "()V")
        (if (dex-if-nez (java-field "vertical"))
          (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "startScroll" "(IIII)V" 0 from 0
            (dex-sub-int to from))
          (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "startScroll" "(IIII)V" from 0
            (dex-sub-int to from) 0))
        (dex-invoke-virtual (java-field "view") "~View;" "postOnAnimation" "(~Runnable;)V" (java-field "step")))))
  (:method "step" "()V" () (:private)
    (when (not (dex-if-nez (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "computeScrollOffset"
                             "()Z")))
      (java-return))
    (dex-invoke-interface (java-field "target") "~ScrollDrag$Target;" "scrollToPosition" "(I)V"
      (if (dex-if-nez (java-field "vertical"))
        (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "getCurrY" "()I")
        (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "getCurrX" "()I")))
    (when (not (dex-if-nez (dex-invoke-virtual (java-field "scroller") "~OverScroller;" "isFinished" "()Z")))
      (dex-invoke-virtual (java-field "view") "~View;" "postOnAnimation" "(~Runnable;)V" (java-field "step")))))
(java-class "~ScrollDrag$Target;"
  (:super "~Object;" :access (:static :abstract :interface) :source t :outer "~ScrollDrag;")
  (:method "position" "()I" () (:public :abstract))
  (:method "range" "()I" () (:public :abstract))
  (:method "scrollToPosition" "(I)V" (position) (:public :abstract)))
(java-class "~ScrollView;"
  (:super "~FrameLayout;" :access (:public) :source t)
  (:fields "Z" (:private) "fillViewport" "smoothScrolling")
  (:field "drag" "~ScrollDrag;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "smoothScrolling" 1)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setDescendantFocusability" "(I)V"
      (dex-sget "~ViewGroup;" "FOCUS_AFTER_DESCENDANTS" "I"))
    (dex-invoke-virtual this :self "setWillNotDraw" "(Z)V" 0)
    (when (dex-if-nez attrs)
      (java-set-field "fillViewport"
        (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
          (dex-const-string "http://schemas.android.com/apk/res/android") (dex-const-string "fillViewport") 0)))
    (java-set-field "drag" (java-new "~ScrollDrag;" "(~View;~ScrollDrag$Target;Z)V" this
                             (java-new "~ScrollView$1;" "(~ScrollView;)V" this) 1)))
  (:method "one" "(~ViewGroup;)V" (g) (:private :static)
    (when (dex-if-gtz (dex-invoke-virtual g "~ViewGroup;" "getChildCount" "()I"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "ScrollView can host only one direct child")))))
  (:method "addView" "(~View;)V" (child) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;)V" child))
  (:method "addView" "(~View;I)V" (child index) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;I)V" child index))
  (:method "addView" "(~View;~ViewGroup$LayoutParams;)V" (child params) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;~ViewGroup$LayoutParams;)V" child params))
  (:method "addView" "(~View;I~ViewGroup$LayoutParams;)V" (child index params) (:public)
    (java-static "one" this)
    (dex-invoke-super this "~FrameLayout;" "addView" "(~View;I~ViewGroup$LayoutParams;)V" child index params))
  (:get "isFillViewport" "fillViewport")
  (:method "setFillViewport" "(Z)V" (fill-viewport) (:public)
    (when (dex-if-ne (java-field "fillViewport") fill-viewport)
      (progn
        (java-set-field "fillViewport" fill-viewport)
        (dex-invoke-virtual this :self "requestLayout" "()V"))))
  (:get "isSmoothScrollingEnabled" "smoothScrolling")
  (:set "setSmoothScrollingEnabled" "smoothScrolling" smooth-scrolling-enabled)
  (:method "getMaxScrollAmount" "()I" () (:public)
    (java-return (dex-float-to-int (dex-mul-float (dex-const-float #x3F000000)
                                     (dex-int-to-float (dex-invoke-virtual this :self "getHeight" "()I"))))))
  (:method "viewport" "()I" () (:private)
    (java-return (dex-sub-int
                   (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
                     (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                   (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))
  (:method "getScrollRange" "()I" () (:private)
    (when (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I")) (java-return 0))
    (let ((c (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)))
      (let ((lp (dex-check-cast "~ViewGroup$MarginLayoutParams;"
                  (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
        (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0
                       (dex-sub-int
                         (dex-add-int
                           (dex-add-int (dex-invoke-virtual c "~View;" "getHeight" "()I")
                             (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                           (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))
                         (java-self "viewport" this)))))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((w 0))
      (let ((h 0))
        (let ((state 0))
          (let ((c (if (dex-if-gtz (dex-invoke-virtual this :self "getChildCount" "()I"))
                     (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0)
                     0)))
            (when (and
                    (dex-if-nez c)
                    (dex-if-ne (dex-invoke-virtual c "~View;" "getVisibility" "()I")
                      (dex-sget "~View;" "GONE" "I")))
              (let ((lp (dex-check-cast "~ViewGroup$MarginLayoutParams;"
                          (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
                (let ((ws (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I" width-measure-spec
                            (dex-add-int
                              (dex-add-int
                                (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                                  (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                                (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                              (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                            (dex-iget lp "~ViewGroup$LayoutParams;" "width" "I"))))
                  (dex-invoke-virtual c "~View;" "measure" "(II)V" ws
                    (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" 0
                      (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")))
                  (setq w (dex-add-int
                            (dex-add-int (dex-invoke-virtual c "~View;" "getMeasuredWidth" "()I")
                              (dex-iget lp "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                            (dex-iget lp "~ViewGroup$MarginLayoutParams;" "rightMargin" "I")))
                  (setq h (dex-add-int
                            (dex-add-int (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I")
                              (dex-iget lp "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                            (dex-iget lp "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I")))
                  (setq state (dex-invoke-virtual c "~View;" "getMeasuredState" "()I")))))
            (setq w (dex-invoke-static "~Math;" "max" "(II)I"
                      (dex-add-int (dex-add-int w (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                        (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                      (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")))
            (setq h (dex-invoke-static "~Math;" "max" "(II)I"
                      (dex-add-int (dex-add-int h (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                        (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                      (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
            (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
              (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" w width-measure-spec state)
              (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" h height-measure-spec 0))
            (when (or
                    (or (dex-if-eqz c) (not (dex-if-nez (java-field "fillViewport"))))
                    (dex-if-eq (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" height-measure-spec)
                      (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")))
              (java-return))
            (let ((lp-2 (dex-check-cast "~ViewGroup$MarginLayoutParams;"
                          (dex-invoke-virtual c "~View;" "getLayoutParams" "()~ViewGroup$LayoutParams;"))))
              (let ((height (dex-sub-int
                              (dex-sub-int
                                (dex-sub-int
                                  (dex-sub-int (dex-invoke-virtual this :self "getMeasuredHeight" "()I")
                                    (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                                  (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                                (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "topMargin" "I"))
                              (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "bottomMargin" "I"))))
                (when (dex-if-lt (dex-invoke-virtual c "~View;" "getMeasuredHeight" "()I") height)
                  (let ((ws-2 (dex-invoke-static "~ViewGroup;" "getChildMeasureSpec" "(III)I"
                                width-measure-spec
                                (dex-add-int
                                  (dex-add-int
                                    (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                                      (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                                    (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "leftMargin" "I"))
                                  (dex-iget lp-2 "~ViewGroup$MarginLayoutParams;" "rightMargin" "I"))
                                (dex-iget lp-2 "~ViewGroup$LayoutParams;" "width" "I"))))
                    (dex-invoke-virtual c "~View;" "measure" "(II)V" ws-2
                      (dex-invoke-static "~View$MeasureSpec;" "makeMeasureSpec" "(II)I" height
                        (dex-sget "~View$MeasureSpec;" "EXACTLY" "I"))))))))))))
  (:method "onLayout" "(ZIIII)V" (changed l t% r b) (:protected)
    (dex-invoke-super this "~FrameLayout;" "onLayout" "(ZIIII)V" changed l t% r b)
    (java-self "scrollTo" this (dex-invoke-virtual this :self "getScrollX" "()I")
      (dex-invoke-virtual this :self "getScrollY" "()I")))
  (:method "scrollTo" "(II)V" (x y) (:public)
    (when (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I"))
      (progn (dex-invoke-super this "~FrameLayout;" "scrollTo" "(II)V" x y) (java-return)))
    (dex-invoke-super this "~FrameLayout;" "scrollTo" "(II)V" x
      (dex-invoke-static "~Math;" "max" "(II)I" 0
        (dex-invoke-static "~Math;" "min" "(II)I" (java-self "getScrollRange" this) y))))
  (:method "smoothScrollBy" "(II)V" (dx dy) (:public :final)
    (if (dex-if-nez (java-field "smoothScrolling"))
      (dex-invoke-virtual (java-field "drag") "~ScrollDrag;" "smoothScrollBy" "(I)V" dy)
      (dex-invoke-virtual this :self "scrollBy" "(II)V" dx dy)))
  (:method "smoothScrollTo" "(II)V" (x y) (:public :final)
    (java-self "smoothScrollBy" this (dex-sub-int x (dex-invoke-virtual this :self "getScrollX" "()I"))
      (dex-sub-int y (dex-invoke-virtual this :self "getScrollY" "()I"))))
  (:delegate "fling" "(I)V" (velocity-y) "drag")
  (:method "fullScroll" "(I)Z" (direction) (:public)
    (java-return (java-self "scrollToEdge" this
                   (if (dex-if-eq direction (dex-sget "~View;" "FOCUS_DOWN" "I"))
                     (java-self "getScrollRange" this)
                     0))))
  (:method "pageScroll" "(I)Z" (direction) (:public)
    (java-return (java-self "scrollToEdge" this
                   (dex-add-int (dex-invoke-virtual this :self "getScrollY" "()I")
                     (if (dex-if-eq direction (dex-sget "~View;" "FOCUS_DOWN" "I"))
                       (java-self "viewport" this)
                       (dex-neg-int (java-self "viewport" this)))))))
  (:method "arrowScroll" "(I)Z" (direction) (:public)
    (java-return (java-self "scrollToEdge" this
                   (dex-add-int (dex-invoke-virtual this :self "getScrollY" "()I")
                     (if (dex-if-eq direction (dex-sget "~View;" "FOCUS_DOWN" "I"))
                       (dex-div-int (java-self "getMaxScrollAmount" this) 5)
                       (dex-div-int (dex-neg-int (java-self "getMaxScrollAmount" this)) 5))))))
  (:method "scrollToEdge" "(I)Z" (y) (:private)
    (let ((target (dex-invoke-static "~Math;" "max" "(II)I" 0
                    (dex-invoke-static "~Math;" "min" "(II)I" (java-self "getScrollRange" this) y))))
      (when (dex-if-eq target (dex-invoke-virtual this :self "getScrollY" "()I")) (java-return 0))
      (java-self "smoothScrollTo" this (dex-invoke-virtual this :self "getScrollX" "()I") target)
      (java-return 1)))
  (:method "dispatchKeyEvent" "(~KeyEvent;)Z" (event) (:public)
    (java-return (b2i (or
                        (dex-if-nez (dex-invoke-super this "~FrameLayout;" "dispatchKeyEvent" "(~KeyEvent;)Z"
                                      event))
                        (dex-if-nez (java-self "executeKeyEvent" this event))))))
  (:method "executeKeyEvent" "(~KeyEvent;)Z" (event) (:public)
    (when (dex-if-ne (dex-invoke-virtual event "~KeyEvent;" "getAction" "()I")
            (dex-sget "~KeyEvent;" "ACTION_DOWN" "I"))
      (java-return 0))
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual event "~KeyEvent;" "getKeyCode" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((19) case-3) ((20) case-4) ((62) case-5) (:default case-6))
          case-3
          (java-return (if (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isAltPressed" "()Z"))
                         (java-self "fullScroll" this (dex-sget "~View;" "FOCUS_UP" "I"))
                         (java-self "arrowScroll" this (dex-sget "~View;" "FOCUS_UP" "I"))))
          case-4
          (java-return (if (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isAltPressed" "()Z"))
                         (java-self "fullScroll" this (dex-sget "~View;" "FOCUS_DOWN" "I"))
                         (java-self "arrowScroll" this (dex-sget "~View;" "FOCUS_DOWN" "I"))))
          case-5
          (java-return (java-self "pageScroll" this
                         (if (dex-if-nez (dex-invoke-virtual event "~KeyEvent;" "isShiftPressed" "()Z"))
                           (dex-sget "~View;" "FOCUS_UP" "I")
                           (dex-sget "~View;" "FOCUS_DOWN" "I"))))
          case-6
          (java-return 0)))))
  (:method "onInterceptTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (java-return (dex-invoke-virtual (java-field "drag") "~ScrollDrag;" "intercept" "(~MotionEvent;)Z" ev)))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (java-return (dex-invoke-virtual (java-field "drag") "~ScrollDrag;" "touch" "(~MotionEvent;)Z" ev)))
  (:method "computeVerticalScrollRange" "()I" () (:protected)
    (when (dex-if-eqz (dex-invoke-virtual this :self "getChildCount" "()I"))
      (java-return (java-self "viewport" this)))
    (java-return (dex-invoke-static "~Math;" "max" "(II)I" (java-self "viewport" this)
                   (dex-invoke-virtual (dex-invoke-virtual this :self "getChildAt" "(I)~View;" 0) "~View;"
                     "getBottom" "()I"))))
  (:method "computeVerticalScrollOffset" "()I" () (:protected)
    (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0
                   (dex-invoke-super this "~FrameLayout;" "computeVerticalScrollOffset" "()I"))))
  (:method "requestChildRectangleOnScreen" "(~View;~Rect;Z)Z" (child rectangle immediate) (:public)
    (let ((top (dex-sub-int
                 (dex-add-int (dex-invoke-virtual child "~View;" "getTop" "()I")
                   (dex-iget rectangle "~Rect;" "top" "I")) (dex-invoke-virtual this :self "getScrollY" "()I"))))
      (let ((bottom (dex-sub-int
                      (dex-add-int (dex-invoke-virtual child "~View;" "getTop" "()I")
                        (dex-iget rectangle "~Rect;" "bottom" "I"))
                      (dex-invoke-virtual this :self "getScrollY" "()I"))))
        (let ((delta (if (dex-if-ltz top)
                       top
                       (if (dex-if-gt bottom (java-self "viewport" this))
                         (dex-invoke-static "~Math;" "min" "(II)I"
                           (dex-sub-int bottom (java-self "viewport" this)) top)
                         0))))
          (when (dex-if-eqz delta) (java-return 0))
          (if (dex-if-nez immediate)
            (dex-invoke-virtual this :self "scrollBy" "(II)V" 0 delta)
            (java-self "smoothScrollBy" this 0 delta))
          (java-return 1)))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~ScrollView$1;"
  (:super "~Object;" :interfaces ("~ScrollDrag$Target;") :source t)
  (:field "this$0" "~ScrollView;" (:final :synthetic))
  (:method "<init>" "(~ScrollView;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "position" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "this$0") "~ScrollView;" "getScrollY" "()I")))
  (:method "range" "()I" () (:public)
    (java-return (dex-invoke-direct (java-field "this$0") "~ScrollView;" "getScrollRange" "()I")))
  (:method "scrollToPosition" "(I)V" (position) (:public)
    (dex-invoke-virtual (java-field "this$0") "~ScrollView;" "scrollTo" "(II)V"
      (dex-invoke-virtual (java-field "this$0") "~ScrollView;" "getScrollX" "()I") position)))
(java-class "~Scroller;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~ScrollAxis;" (:private :final) "x" "y")
  (:field "interpolator" "~Interpolator;" (:private :final))
  (:field "ppi" "F" (:private :final))
  (:field "deceleration" "F" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~Interpolator;)V" context 0))
  (:method "<init>" "(~Context;~Interpolator;)V" (context interpolator) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~Interpolator;Z)V" context interpolator 1))
  (:method "<init>" "(~Context;~Interpolator;Z)V" (context interpolator flywheel) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" (java-new "~ScrollAxis;" "()V"))
    (java-set-field "y" (java-new "~ScrollAxis;" "()V"))
    (java-set-field "interpolator" interpolator)
    (java-set-field "ppi" (dex-mul-float
                            (dex-iget
                              (dex-invoke-virtual
                                (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                                "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;") "~DisplayMetrics;"
                              "density" "F") (dex-const-float #x43200000)))
    (java-self "setFriction" this (dex-invoke-static "~ViewConfiguration;" "getScrollFriction" "()F")))
  (:method "setFriction" "(F)V" (friction) (:public :final)
    (java-set-field "deceleration"
      (dex-mul-float
        (dex-mul-float
          (dex-mul-float (dex-sget "~SensorManager;" "GRAVITY_EARTH" "F") (dex-const-float #x421D7AE1))
          (java-field "ppi")) friction)))
  (:method "isFinished" "()Z" () (:public :final)
    (java-return (b2i (and
                        (dex-if-nez (dex-iget-boolean (java-field "x") "~ScrollAxis;" "finished" "Z"))
                        (dex-if-nez (dex-iget-boolean (java-field "y") "~ScrollAxis;" "finished" "Z"))))))
  (:method "forceFinished" "(Z)V" (finished) (:public :final)
    (let* ((%object-1 (java-field "x"))) (dex-iput-boolean %object-1 "~ScrollAxis;" "finished" "Z" finished))
    (let* ((%object-2 (java-field "y"))) (dex-iput-boolean %object-2 "~ScrollAxis;" "finished" "Z" finished)))
  (:method "getDuration" "()I" () (:public :final)
    (java-return (dex-invoke-static "~Math;" "max" "(II)I"
                   (dex-iget (java-field "x") "~ScrollAxis;" "duration" "I")
                   (dex-iget (java-field "y") "~ScrollAxis;" "duration" "I"))))
  (:method "getCurrX" "()I" () (:public :final)
    (java-return (dex-iget (java-field "x") "~ScrollAxis;" "curr" "I")))
  (:method "getCurrY" "()I" () (:public :final)
    (java-return (dex-iget (java-field "y") "~ScrollAxis;" "curr" "I")))
  (:method "getCurrVelocity" "()F" () (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (java-return (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                          (dex-float-to-double (dex-invoke-virtual (java-field "x")
                                                                 "~ScrollAxis;" "velocity" "(J)F" now))
                                          (dex-float-to-double (dex-invoke-virtual (java-field "y")
                                                                 "~ScrollAxis;" "velocity" "(J)F" now)))))))
  (:method "getStartX" "()I" () (:public :final)
    (java-return (dex-iget (java-field "x") "~ScrollAxis;" "start" "I")))
  (:method "getStartY" "()I" () (:public :final)
    (java-return (dex-iget (java-field "y") "~ScrollAxis;" "start" "I")))
  (:method "getFinalX" "()I" () (:public :final)
    (java-return (dex-iget (java-field "x") "~ScrollAxis;" "fin" "I")))
  (:method "getFinalY" "()I" () (:public :final)
    (java-return (dex-iget (java-field "y") "~ScrollAxis;" "fin" "I")))
  (:method "computeScrollOffset" "()Z" () (:public)
    (when (dex-if-nez (java-self "isFinished" this)) (java-return 0))
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "update" "(J~Interpolator;)Z" now
        (java-field "interpolator"))
      (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "update" "(J~Interpolator;)Z" now
        (java-field "interpolator"))
      (java-return 1)))
  (:method "startScroll" "(IIII)V" (start-x start-y dx dy) (:public)
    (dex-invoke-virtual this :self "startScroll" "(IIIII)V" start-x start-y dx dy 250))
  (:method "startScroll" "(IIIII)V" (start-x start-y dx dy duration) (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "startScroll" "(IIIJ)V" start-x dx duration now)
      (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "startScroll" "(IIIJ)V" start-y dy duration now)))
  (:method "fling" "(IIIIIIII)V" (start-x start-y velocity-x velocity-y min-x max-x min-y max-y) (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (let ((v (dex-invoke-static "~Math;" "hypot" "(DD)D" (dex-int-to-double velocity-x)
                 (dex-int-to-double velocity-y))))
        (let ((ax (if (dex-if-gtz (dex-cmpl-double v (dex-int-to-double 0)))
                    (dex-double-to-float (dex-div-double
                                           (dex-float-to-double (dex-mul-float (java-field "deceleration")
                                                                  (dex-int-to-float (dex-invoke-static
                                                                                      "~Math;" "abs" "(I)I"
                                                                                      velocity-x)))) v))
                    (java-field "deceleration"))))
          (let ((ay (if (dex-if-gtz (dex-cmpl-double v (dex-int-to-double 0)))
                      (dex-double-to-float (dex-div-double
                                             (dex-float-to-double (dex-mul-float (java-field "deceleration")
                                                                    (dex-int-to-float (dex-invoke-static
                                                                                        "~Math;" "abs" "(I)I"
                                                                                        velocity-y)))) v))
                      (java-field "deceleration"))))
            (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "fling" "(IIIIFJ)V" start-x velocity-x min-x
              max-x (dex-invoke-static "~Math;" "max" "(FF)F" ax (dex-const-float #x3A83126F)) now)
            (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "fling" "(IIIIFJ)V" start-y velocity-y min-y
              max-y (dex-invoke-static "~Math;" "max" "(FF)F" ay (dex-const-float #x3A83126F)) now))))))
  (:method "abortAnimation" "()V" () (:public)
    (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "abort" "()V")
    (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "abort" "()V"))
  (:method "extendDuration" "(I)V" (extend) (:public)
    (let ((now (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J")))
      (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "extend" "(IJ)V" extend now)
      (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "extend" "(IJ)V" extend now)))
  (:method "timePassed" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "elapsed" "(J)I"
                   (dex-invoke-static "~AnimationUtils;" "currentAnimationTimeMillis" "()J"))))
  (:method "setFinalX" "(I)V" (new-x) (:public)
    (dex-invoke-virtual (java-field "x") "~ScrollAxis;" "setFinal" "(I)V" new-x))
  (:method "setFinalY" "(I)V" (new-y) (:public)
    (dex-invoke-virtual (java-field "y") "~ScrollAxis;" "setFinal" "(I)V" new-y)))
(java-class "~SeekBar;"
  (:super "~AbsSeekBar;" :access (:public) :source t)
  (:field "listener" "~SeekBar$OnSeekBarChangeListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:set "setOnSeekBarChangeListener" "listener" l)
  (:method "onProgressRefresh" "(Z)V" (from-user) ()
    (when (dex-if-nez (java-field "listener"))
      (dex-invoke-interface (java-field "listener") "~SeekBar$OnSeekBarChangeListener;" "onProgressChanged"
        "(~SeekBar;IZ)V" this (dex-invoke-virtual this :self "getProgress" "()I") from-user)))
  (:method "onStartTrackingTouch" "()V" () ()
    (when (dex-if-nez (java-field "listener"))
      (dex-invoke-interface (java-field "listener") "~SeekBar$OnSeekBarChangeListener;" "onStartTrackingTouch"
        "(~SeekBar;)V" this)))
  (:method "onStopTrackingTouch" "()V" () ()
    (when (dex-if-nez (java-field "listener"))
      (dex-invoke-interface (java-field "listener") "~SeekBar$OnSeekBarChangeListener;" "onStopTrackingTouch"
        "(~SeekBar;)V" this)))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~SeekBar$OnSeekBarChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~SeekBar;")
  (:method "onProgressChanged" "(~SeekBar;IZ)V" (seek-bar progress from-user) (:public :abstract))
  (:method "onStartTrackingTouch" "(~SeekBar;)V" (seek-bar) (:public :abstract))
  (:method "onStopTrackingTouch" "(~SeekBar;)V" (seek-bar) (:public :abstract)))
(java-class "~ShareActionProvider;"
  (:super "~ActionProvider;" :access (:public) :source t)
  (:field "DEFAULT_SHARE_HISTORY_FILE_NAME" "~String;" (:public :static :final)
    (dex-const-string "share_history.xml"))
  (:field "context" "~Context;" (:private :final))
  (:field "historyFileName" "~String;" (:private))
  (:field "shareIntent" "~Intent;" (:private))
  (:field "listener" "Landroid/widget/ShareActionProvider$OnShareTargetSelectedListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~ActionProvider;" "<init>" "(~Context;)V" context)
    (java-set-field "historyFileName" (java-sget "DEFAULT_SHARE_HISTORY_FILE_NAME"))
    (java-set-field "context" context))
  (:set "setOnShareTargetSelectedListener" "listener" listener)
  (:method "onCreateActionView" "()~View;" () (:public)
    (let ((v (java-new "~View;" "(~Context;)V" (java-field "context"))))
      (dex-invoke-virtual v "~View;" "setVisibility" "(I)V" (dex-sget "~View;" "GONE" "I"))
      (java-return v)))
  (:method "hasSubMenu" "()Z" () (:public) (java-return 0))
  (:set "setShareHistoryFileName" "historyFileName" share-history-file)
  (:set "setShareIntent" "shareIntent" share-intent))
(java-class "Landroid/widget/ShareActionProvider$OnShareTargetSelectedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~ShareActionProvider;")
  (:method "onShareTargetSelected" "(~ShareActionProvider;~Intent;)Z" (source intent) (:public :abstract)))
(java-class "~SimpleCursorAdapter;"
  (:super "~ResourceCursorAdapter;" :access (:public) :source t)
  (:fields "[I" (:protected) "mFrom" "mTo")
  (:field "originalFrom" "[~String;" (:private))
  (:field "stringConversionColumn" "I" (:private))
  (:field "stringConverter" "Landroid/widget/SimpleCursorAdapter$CursorToStringConverter;" (:private))
  (:field "viewBinder" "~SimpleCursorAdapter$ViewBinder;" (:private))
  (:method "<init>" "(~Context;I~Cursor;[~String;[I)V" (context layout c from to) (:public :constructor)
    (dex-invoke-direct this "~ResourceCursorAdapter;" "<init>" "(~Context;I~Cursor;)V" context layout c)
    (java-set-field "stringConversionColumn" -1)
    (java-set-field "mTo" to)
    (java-set-field "originalFrom" from)
    (java-self "findColumns" this c from))
  (:method "<init>" "(~Context;I~Cursor;[~String;[II)V" (context layout c from to flags)
      (:public :constructor)
    (dex-invoke-direct this "~ResourceCursorAdapter;" "<init>" "(~Context;I~Cursor;I)V" context layout c flags)
    (java-set-field "stringConversionColumn" -1)
    (java-set-field "mTo" to)
    (java-set-field "originalFrom" from)
    (java-self "findColumns" this c from))
  (:method "findColumns" "(~Cursor;[~String;)V" (c from) (:private)
    (when (dex-if-eqz c) (progn (java-set-field "mFrom" 0) (java-return)))
    (java-set-field "mFrom" (dex-new-array "[I" (dex-array-length from)))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length from)) (setq i (dex-add-int i 1)))
        (let* ((%array-3 (java-field "mFrom")) (%index-4 i))
          (dex-aput %array-3 %index-4
            (dex-invoke-interface c "~Cursor;" "getColumnIndexOrThrow" "(~String;)I" (dex-aget-object from i)))))))
  (:method "bindView" "(~View;~Context;~Cursor;)V" (view context cursor) (:public)
    :form
    (let ((t% 0) (img 0))
      (block method
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-array-length (java-field "mTo"))) (setq i (dex-add-int i 1)))
            (let ((v (dex-invoke-virtual view "~View;" "findViewById" "(I)~View;"
                       (dex-aget (java-field "mTo") i))))
              (when (dex-if-eqz v) (return-from continue))
              (when (and
                      (dex-if-nez (java-field "viewBinder"))
                      (dex-if-nez (dex-invoke-interface (java-field "viewBinder")
                                    "~SimpleCursorAdapter$ViewBinder;" "setViewValue" "(~View;~Cursor;I)Z" v
                                    cursor (dex-aget (java-field "mFrom") i))))
                (return-from continue))
              (let ((text (dex-invoke-interface cursor "~Cursor;" "getString" "(I)~String;"
                            (dex-aget (java-field "mFrom") i))))
                (when (dex-if-eqz text) (setq text (dex-const-string "")))
                (if (java-instance t% "~TextView;" v)
                  (java-self "setViewText" this t% text)
                  (if (java-instance img "~ImageView;" v)
                    (java-self "setViewImage" this img text)
                    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                                 (java-string
                                   ("~String;" (dex-invoke-virtual
                                                 (dex-invoke-virtual v "~View;" "getClass" "()~Class;")
                                                 "~Class;" "getName" "()~String;"))
                                   " is not a view that can be bound by this SimpleCursorAdapter"))))))))))))
  (:get "getViewBinder" "viewBinder")
  (:set "setViewBinder" "viewBinder" view-binder)
  (:method "setViewImage" "(~ImageView;~String;)V" (v value) (:public)
    (dex-try
      (dex-invoke-virtual v "~ImageView;" "setImageResource" "(I)V"
        (dex-invoke-static "~Integer;" "parseInt" "(~String;)I" value))
      (:catch ("Ljava/lang/NumberFormatException;") e
        (dex-invoke-virtual v "~ImageView;" "setImageURI" "(~Uri;)V"
          (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" value)))))
  (:method "setViewText" "(~TextView;~String;)V" (v text) (:public)
    (dex-invoke-virtual v "~TextView;" "setText" "(~CharSequence;)V" text))
  (:get "getStringConversionColumn" "stringConversionColumn")
  (:set "setStringConversionColumn" "stringConversionColumn" string-conversion-column)
  (:get "getCursorToStringConverter" "stringConverter")
  (:set "setCursorToStringConverter" "stringConverter" cursor-to-string-converter)
  (:method "convertToString" "(~Cursor;)~CharSequence;" (cursor) (:public)
    (when (dex-if-nez (java-field "stringConverter"))
      (java-return (dex-invoke-interface (java-field "stringConverter")
                     "Landroid/widget/SimpleCursorAdapter$CursorToStringConverter;" "convertToString"
                     "(~Cursor;)~CharSequence;" cursor)))
    (when (dex-if-gt (java-field "stringConversionColumn") -1)
      (java-return (dex-invoke-interface cursor "~Cursor;" "getString" "(I)~String;"
                     (java-field "stringConversionColumn"))))
    (java-return (dex-invoke-super this "~ResourceCursorAdapter;" "convertToString" "(~Cursor;)~CharSequence;"
                   cursor)))
  (:method "swapCursor" "(~Cursor;)~Cursor;" (c) (:public)
    (java-self "findColumns" this c (java-field "originalFrom"))
    (java-return (dex-invoke-super this "~ResourceCursorAdapter;" "swapCursor" "(~Cursor;)~Cursor;" c)))
  (:method "changeCursorAndColumns" "(~Cursor;[~String;[I)V" (c from to) (:public)
    (java-set-field "originalFrom" from)
    (java-set-field "mTo" to)
    (java-self "findColumns" this c (java-field "originalFrom"))
    (dex-invoke-super this "~ResourceCursorAdapter;" "changeCursor" "(~Cursor;)V" c)))
(java-class "~SimpleCursorAdapter$ViewBinder;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~SimpleCursorAdapter;")
  (:method "setViewValue" "(~View;~Cursor;I)Z" (view cursor column-index) (:public :abstract)))
(java-class "Landroid/widget/SimpleCursorAdapter$CursorToStringConverter;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~SimpleCursorAdapter;")
  (:method "convertToString" "(~Cursor;)~CharSequence;" (cursor) (:public :abstract)))
(java-class "~Space;"
  (:super "~View;" :access (:public :final) :source t)
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (when (dex-if-eq (dex-invoke-virtual this :self "getVisibility" "()I") (dex-sget "~View;" "VISIBLE" "I"))
      (dex-invoke-virtual this :self "setVisibility" "(I)V" (dex-sget "~View;" "INVISIBLE" "I"))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public))
  (:method "size" "(II)I" (size spec) (:private :static)
    (let ((mode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" spec)))
      (let ((spec-size (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" spec)))
        (java-return (if (dex-if-eq mode (dex-sget "~View$MeasureSpec;" "AT_MOST" "I"))
                       (dex-invoke-static "~Math;" "min" "(II)I" size spec-size)
                       (if (dex-if-eq mode (dex-sget "~View$MeasureSpec;" "EXACTLY" "I")) spec-size size))))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
      (java-static "size" (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I") width-measure-spec)
      (java-static "size" (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")
        height-measure-spec))))
(java-class "~Spinner;"
  (:super "~AbsSpinner;" :access (:public) :source t)
  (:consts ("MODE_DIALOG" 0) ("MODE_DROPDOWN" 1))
  (:field "mode" "I" (:private :final))
  (:fields "I" (:private) "dropDownWidth" "dropDownHorizontalOffset" "dropDownVerticalOffset" "gravity")
  (:field "popupBackground" "~Drawable;" (:private))
  (:field "prompt" "~CharSequence;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;I)V" (context mode) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;III)V" context 0 0 0 mode))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;III)V" context attrs def-style-attr 0 -1))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr mode) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;III)V" context attrs def-style-attr 0 mode))
  (:method "<init>" "(~Context;~AttributeSet;III)V" (context attrs def-style-attr def-style-res mode)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;III~Resources$Theme;)V" context attrs
      def-style-attr def-style-res mode 0))
  (:method "<init>" "(~Context;~AttributeSet;III~Resources$Theme;)V"
      (context attrs def-style-attr def-style-res mode popup-theme) (:public :constructor)
    (dex-invoke-direct this "~AbsSpinner;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "dropDownWidth" -2)
    (java-set-field "gravity" (dex-sget "~Gravity;" "CENTER" "I"))
    (when (dex-if-eq mode -1)
      (setq mode (if (dex-if-nez attrs)
                   (dex-invoke-interface attrs "~AttributeSet;" "getAttributeIntValue" "(~String;~String;I)I"
                     (dex-const-string "http://schemas.android.com/apk/res/android")
                     (dex-const-string "spinnerMode") (java-sget "MODE_DROPDOWN"))
                   (java-sget "MODE_DROPDOWN"))))
    (java-set-field "mode" mode)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setClickable" "(Z)V" 1))
  (:method "setAdapter" "(~SpinnerAdapter;)V" (adapter) (:public)
    (when (and
            (dex-if-nez adapter)
            (dex-if-ne (dex-invoke-interface adapter "~SpinnerAdapter;" "getViewTypeCount" "()I") 1))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Spinner adapter view type count must be 1"))))
    (dex-invoke-super this "~AbsSpinner;" "setAdapter" "(~SpinnerAdapter;)V" adapter))
  (:get "getMode" "mode")
  (:set "setPopupBackgroundDrawable" "popupBackground" background)
  (:method "setPopupBackgroundResource" "(I)V" (res-id) (:public)
    (java-self "setPopupBackgroundDrawable" this
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:get "getPopupBackground" "popupBackground")
  (:set "setDropDownVerticalOffset" "dropDownVerticalOffset" pixels)
  (:get "getDropDownVerticalOffset" "dropDownVerticalOffset")
  (:set "setDropDownHorizontalOffset" "dropDownHorizontalOffset" pixels)
  (:get "getDropDownHorizontalOffset" "dropDownHorizontalOffset")
  (:set "setDropDownWidth" "dropDownWidth" pixels)
  (:get "getDropDownWidth" "dropDownWidth")
  (:method "setGravity" "(I)V" (gravity) (:public)
    (when (dex-if-ne (java-field "gravity") gravity)
      (progn (java-set-field "gravity" gravity) (dex-invoke-virtual this :self "requestLayout" "()V"))))
  (:get "getGravity" "gravity")
  (:set "setPrompt" "prompt" prompt)
  (:method "setPromptId" "(I)V" (prompt-id) (:public)
    (java-self "setPrompt" this
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getText"
        "(I)~CharSequence;" prompt-id)))
  (:get "getPrompt" "prompt")
  (:method "getBaseline" "()I" () (:public)
    (let ((c (dex-invoke-virtual this :self "getSelectedView" "()~View;")))
      (java-return (if (and (dex-if-nez c) (dex-if-gez (dex-invoke-virtual c "~View;" "getBaseline" "()I")))
                     (dex-add-int (dex-invoke-virtual c "~View;" "getTop" "()I")
                       (dex-invoke-virtual c "~View;" "getBaseline" "()I"))
                     -1))))
  (:method "performClick" "()Z" () (:public)
    (let ((handled (dex-invoke-super this "~AbsSpinner;" "performClick" "()Z")))
      (java-return (b2i (or
                          (dex-if-nez handled)
                          (dex-if-gtz (dex-invoke-virtual this :self "getCount" "()I")))))))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (event) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual this :self "isEnabled" "()Z")))
      (java-return (dex-invoke-virtual this :self "isClickable" "()Z")))
    (if (dex-if-eq (dex-invoke-virtual event "~MotionEvent;" "getActionMasked" "()I")
          (dex-sget "~MotionEvent;" "ACTION_DOWN" "I"))
      (dex-invoke-virtual this :self "setPressed" "(Z)V" 1)
      (if (dex-if-eq (dex-invoke-virtual event "~MotionEvent;" "getActionMasked" "()I")
            (dex-sget "~MotionEvent;" "ACTION_UP" "I"))
        (progn (dex-invoke-virtual this :self "setPressed" "(Z)V" 0) (java-self "performClick" this))
        (when (dex-if-eq (dex-invoke-virtual event "~MotionEvent;" "getActionMasked" "()I")
                (dex-sget "~MotionEvent;" "ACTION_CANCEL" "I"))
          (dex-invoke-virtual this :self "setPressed" "(Z)V" 0))))
    (java-return 1))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((v (dex-invoke-virtual this :self "selectedItemView" "()~View;")))
      (let ((w 0))
        (let ((h 0))
          (when (dex-if-nez v)
            (progn
              (dex-invoke-virtual this :self "measureChild" "(~View;II)V" v width-measure-spec
                height-measure-spec)
              (setq w (dex-invoke-virtual v "~View;" "getMeasuredWidth" "()I"))
              (setq h (dex-invoke-virtual v "~View;" "getMeasuredHeight" "()I"))))
          (setq w (dex-invoke-static "~Math;" "max" "(II)I"
                    (dex-add-int (dex-add-int w (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                      (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                    (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")))
          (setq h (dex-invoke-static "~Math;" "max" "(II)I"
                    (dex-add-int (dex-add-int h (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                      (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                    (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")))
          (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
            (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" w width-measure-spec 0)
            (dex-invoke-static "~View;" "resolveSizeAndState" "(III)I" h height-measure-spec 0))))))
  (:method "onLayout" "(ZIIII)V" (changed l t% r b) (:protected)
    (let ((v (dex-invoke-virtual this :self "getSelectedView" "()~View;")))
      (when (dex-if-eqz v) (java-return))
      (let ((w (dex-invoke-virtual v "~View;" "getMeasuredWidth" "()I")))
        (let ((h (dex-invoke-virtual v "~View;" "getMeasuredHeight" "()I")))
          (let ((inner (dex-sub-int
                         (dex-sub-int (dex-sub-int r l) (dex-invoke-virtual this :self "getPaddingLeft" "()I"))
                         (dex-invoke-virtual this :self "getPaddingRight" "()I"))))
            (let ((x (dex-invoke-virtual this :self "getPaddingLeft" "()I")))
              (let ((hg (dex-and-int
                          (dex-invoke-static "~Gravity;" "getAbsoluteGravity" "(II)I" (java-field "gravity")
                            (dex-invoke-virtual this :self "getLayoutDirection" "()I"))
                          (dex-sget "~Gravity;" "HORIZONTAL_GRAVITY_MASK" "I"))))
                (if (dex-if-eq hg (dex-sget "~Gravity;" "CENTER_HORIZONTAL" "I"))
                  (setq x (dex-add-int x (dex-div-int (dex-sub-int inner w) 2)))
                  (when (dex-if-eq hg (dex-sget "~Gravity;" "RIGHT" "I"))
                    (setq x (dex-add-int x (dex-sub-int inner w)))))
                (let ((y (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                           (dex-div-int
                             (dex-sub-int
                               (dex-sub-int
                                 (dex-sub-int (dex-sub-int b t%)
                                   (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                                 (dex-invoke-virtual this :self "getPaddingBottom" "()I")) h) 2))))
                  (dex-invoke-virtual v "~View;" "layout" "(IIII)V" x y (dex-add-int x w) (dex-add-int y h))))))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:bridge "setAdapter" "(~Adapter;)V" "(~SpinnerAdapter;)V"))
(java-class "~SpinnerAdapter;"
  (:super "~Object;" :interfaces ("~Adapter;") :access (:public :abstract :interface) :source t)
  (:method "getDropDownView" "(I~View;~ViewGroup;)~View;" (position convert-view parent) (:public :abstract)))
(java-class "~Switch;"
  (:super "~CompoundButton;" :access (:public) :source t)
  (:fields "~CharSequence;" (:private) "textOn" "textOff")
  (:fields "Z" (:private) "showText" "splitTrack")
  (:fields "~Drawable;" (:private) "thumb" "track")
  (:fields "~ColorStateList;" (:private) "thumbTint" "trackTint")
  (:fields "I" (:private) "minWidth" "thumbPadding" "switchPadding")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:super-init "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res))
  (:get "getTextOn" "textOn")
  (:method "setTextOn" "(~CharSequence;)V" (text-on) (:public)
    (java-set-field "textOn" text-on)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getTextOff" "textOff")
  (:method "setTextOff" "(~CharSequence;)V" (text-off) (:public)
    (java-set-field "textOff" text-off)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:method "setShowText" "(Z)V" (show-text) (:public)
    (java-set-field "showText" show-text)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getShowText" "showText")
  (:set "setSplitTrack" "splitTrack" split-track)
  (:get "getSplitTrack" "splitTrack")
  (:method "setThumbDrawable" "(~Drawable;)V" (thumb) (:public)
    (java-set-field "thumb" thumb)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:method "setThumbResource" "(I)V" (res-id) (:public)
    (java-self "setThumbDrawable" this
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:get "getThumbDrawable" "thumb")
  (:method "setTrackDrawable" "(~Drawable;)V" (track) (:public)
    (java-set-field "track" track)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:method "setTrackResource" "(I)V" (res-id) (:public)
    (java-self "setTrackDrawable" this
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:get "getTrackDrawable" "track")
  (:method "setThumbTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "thumbTint" tint)
    (when (dex-if-nez (java-field "thumb"))
      (dex-invoke-virtual (java-field "thumb") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:get "getThumbTintList" "thumbTint")
  (:method "setTrackTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "trackTint" tint)
    (when (dex-if-nez (java-field "track"))
      (dex-invoke-virtual (java-field "track") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:get "getTrackTintList" "trackTint")
  (:method "setSwitchMinWidth" "(I)V" (pixels) (:public)
    (java-set-field "minWidth" pixels)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getSwitchMinWidth" "minWidth")
  (:method "setThumbTextPadding" "(I)V" (pixels) (:public)
    (java-set-field "thumbPadding" pixels)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getThumbTextPadding" "thumbPadding")
  (:method "setSwitchPadding" "(I)V" (pixels) (:public)
    (java-set-field "switchPadding" pixels)
    (dex-invoke-virtual this :self "requestLayout" "()V"))
  (:get "getSwitchPadding" "switchPadding")
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~TabHost;"
  (:super "~FrameLayout;" :interfaces ("~ViewTreeObserver$OnTouchModeChangeListener;") :access (:public)
    :source t)
  (:field "ID_TABS" "I" (:private :static :final) 16908307)
  (:field "ID_TABCONTENT" "I" (:private :static :final) 16908305)
  (:field "tabWidget" "~TabWidget;" (:private))
  (:field "tabContent" "~FrameLayout;" (:private))
  (:field "tabSpecs" "~ArrayList;" (:private :final))
  (:field "currentTab" "I" (:private))
  (:field "currentView" "~View;" (:private))
  (:field "onTabChangeListener" "~TabHost$OnTabChangeListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;)V" context)
    (java-set-field "tabSpecs" (java-new "~ArrayList;" "(I)V" 2))
    (java-set-field "currentTab" -1))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;)V" context attrs)
    (java-set-field "tabSpecs" (java-new "~ArrayList;" "(I)V" 2))
    (java-set-field "currentTab" -1))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;I)V" context attrs
      def-style-attr)
    (java-set-field "tabSpecs" (java-new "~ArrayList;" "(I)V" 2))
    (java-set-field "currentTab" -1))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "tabSpecs" (java-new "~ArrayList;" "(I)V" 2))
    (java-set-field "currentTab" -1))
  (:method "newTabSpec" "(~String;)~TabHost$TabSpec;" (tag) (:public)
    (when (dex-if-eqz tag)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "tag must be non-null"))))
    (java-return (java-new "~TabHost$TabSpec;" "(~TabHost;~String;)V" this tag)))
  (:method "setup" "()V" () (:public)
    (java-set-field "tabWidget"
      (dex-check-cast "~TabWidget;"
        (dex-invoke-virtual this :self "findViewById" "(I)~View;" (java-sget "ID_TABS"))))
    (when (dex-if-eqz (java-field "tabWidget"))
      (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                   (dex-const-string
                     "Your TabHost must have a TabWidget whose id attribute is 'android.R.id.tabs'"))))
    (let* ((%object-1 (java-field "tabWidget")))
      (dex-iput-object %object-1 "~TabWidget;" "selectionChangedListener" "~TabWidget$OnTabSelectionChanged;"
        (dex-invoke-custom "~TabWidget$OnTabSelectionChanged;" "onTabSelectionChanged" "(IZ)V"
          (:invoke-direct :self "lambda$setup$0" "(IZ)V") this)))
    (java-set-field "tabContent"
      (dex-check-cast "~FrameLayout;"
        (dex-invoke-virtual this :self "findViewById" "(I)~View;" (java-sget "ID_TABCONTENT"))))
    (when (dex-if-eqz (java-field "tabContent"))
      (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                   (dex-const-string
                     "Your TabHost must have a FrameLayout whose id attribute is 'android.R.id.tabcontent'")))))
  (:method "addTab" "(~TabHost$TabSpec;)V" (tab-spec) (:public)
    (when (dex-if-eqz (dex-iget-object tab-spec "~TabHost$TabSpec;" "indicator" "~View;"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "you must specify a way to create the tab indicator."))))
    (when (dex-if-eqz (dex-iget-object tab-spec "~TabHost$TabSpec;" "content" "~TabHost$ContentStrategy;"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "you must specify a way to create the tab content"))))
    (dex-invoke-virtual (java-field "tabWidget") "~TabWidget;" "addView" "(~View;)V"
      (dex-iget-object tab-spec "~TabHost$TabSpec;" "indicator" "~View;"))
    (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "add" "(~Object;)Z" tab-spec)
    (when (dex-if-eq (java-field "currentTab") -1) (java-self "setCurrentTab" this 0)))
  (:method "clearAllTabs" "()V" () (:public)
    (dex-invoke-virtual (java-field "tabWidget") "~TabWidget;" "removeAllViews" "()V")
    (dex-invoke-virtual (java-field "tabContent") "~FrameLayout;" "removeAllViews" "()V")
    (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "clear" "()V")
    (java-set-field "currentTab" -1)
    (java-set-field "currentView" 0)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getTabWidget" "tabWidget")
  (:get "getCurrentTab" "currentTab")
  (:method "getCurrentTabTag" "()~String;" () (:public)
    (java-return (if (and
                       (dex-if-gez (java-field "currentTab"))
                       (dex-if-lt (java-field "currentTab")
                         (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "size" "()I")))
                   (dex-iget-object
                     (dex-check-cast "~TabHost$TabSpec;"
                       (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "get" "(I)~Object;"
                         (java-field "currentTab"))) "~TabHost$TabSpec;" "tag" "~String;")
                   0)))
  (:method "getCurrentTabView" "()~View;" () (:public)
    (java-return (if (and
                       (dex-if-gez (java-field "currentTab"))
                       (dex-if-lt (java-field "currentTab")
                         (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "size" "()I")))
                   (dex-invoke-virtual (java-field "tabWidget") "~TabWidget;" "getChildTabViewAt" "(I)~View;"
                     (java-field "currentTab"))
                   0)))
  (:get "getCurrentView" "currentView")
  (:get "getTabContentView" "tabContent")
  (:method "setCurrentTabByTag" "(~String;)V" (tag) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "size" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-nez (dex-invoke-virtual
                            (dex-iget-object
                              (dex-check-cast "~TabHost$TabSpec;"
                                (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "get" "(I)~Object;"
                                  i)) "~TabHost$TabSpec;" "tag" "~String;") "~String;" "equals" "(~Object;)Z"
                            tag))
          (progn (java-self "setCurrentTab" this i) (java-return))))))
  (:method "setCurrentTab" "(I)V" (index) (:public)
    (when (or
            (or
              (dex-if-ltz index)
              (dex-if-ge index (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "size" "()I")))
            (dex-if-eq index (java-field "currentTab")))
      (java-return))
    (when (dex-if-ne (java-field "currentTab") -1)
      (dex-invoke-interface
        (dex-iget-object
          (dex-check-cast "~TabHost$TabSpec;"
            (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "get" "(I)~Object;"
              (java-field "currentTab"))) "~TabHost$TabSpec;" "content" "~TabHost$ContentStrategy;")
        "~TabHost$ContentStrategy;" "tabClosed" "()V"))
    (java-set-field "currentTab" index)
    (let ((spec (dex-check-cast "~TabHost$TabSpec;"
                  (dex-invoke-virtual (java-field "tabSpecs") "~ArrayList;" "get" "(I)~Object;" index))))
      (dex-invoke-virtual (java-field "tabWidget") "~TabWidget;" "focusCurrentTab" "(I)V"
        (java-field "currentTab"))
      (java-set-field "currentView"
        (dex-invoke-interface (dex-iget-object spec "~TabHost$TabSpec;" "content" "~TabHost$ContentStrategy;")
          "~TabHost$ContentStrategy;" "getContentView" "()~View;"))
      (when (dex-if-eqz (dex-invoke-virtual (java-field "currentView") "~View;" "getParent" "()~ViewParent;"))
        (dex-invoke-virtual (java-field "tabContent") "~FrameLayout;" "addView"
          "(~View;~ViewGroup$LayoutParams;)V" (java-field "currentView")
          (java-new "~ViewGroup$LayoutParams;" "(II)V"
            (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I")
            (dex-sget "~ViewGroup$LayoutParams;" "MATCH_PARENT" "I"))))
      (when (not (dex-if-nez (dex-invoke-virtual (java-field "tabWidget") "~TabWidget;" "hasFocus" "()Z")))
        (dex-invoke-virtual (java-field "currentView") "~View;" "requestFocus" "()Z"))
      (when (dex-if-nez (java-field "onTabChangeListener"))
        (dex-invoke-interface (java-field "onTabChangeListener") "~TabHost$OnTabChangeListener;"
          "onTabChanged" "(~String;)V" (java-self "getCurrentTabTag" this)))))
  (:set "setOnTabChangedListener" "onTabChangeListener" l)
  (:method "onAttachedToWindow" "()V" () (:protected)
    (dex-invoke-super this "~FrameLayout;" "onAttachedToWindow" "()V")
    (dex-invoke-virtual (dex-invoke-virtual this :self "getViewTreeObserver" "()~ViewTreeObserver;")
      "~ViewTreeObserver;" "addOnTouchModeChangeListener" "(~ViewTreeObserver$OnTouchModeChangeListener;)V"
      this))
  (:method "onDetachedFromWindow" "()V" () (:protected)
    (dex-invoke-super this "~FrameLayout;" "onDetachedFromWindow" "()V")
    (dex-invoke-virtual (dex-invoke-virtual this :self "getViewTreeObserver" "()~ViewTreeObserver;")
      "~ViewTreeObserver;" "removeOnTouchModeChangeListener" "(~ViewTreeObserver$OnTouchModeChangeListener;)V"
      this))
  (:method "onTouchModeChanged" "(Z)V" (is-in-touch-mode) (:public))
  (:method "onSaveInstanceState" "()~Parcelable;" () (:protected)
    (java-return (java-new "~TabHost$SavedState;" "(~Parcelable;~String;)V"
                   (dex-invoke-super this "~FrameLayout;" "onSaveInstanceState" "()~Parcelable;")
                   (java-self "getCurrentTabTag" this))))
  (:method "onRestoreInstanceState" "(~Parcelable;)V" (state) (:protected)
    :form
    (let ((s 0))
      (block method
        (when (not (java-instance s "~TabHost$SavedState;" state))
          (progn
            (dex-invoke-super this "~FrameLayout;" "onRestoreInstanceState" "(~Parcelable;)V" state)
            (java-return)))
        (dex-invoke-super this "~FrameLayout;" "onRestoreInstanceState" "(~Parcelable;)V"
          (dex-invoke-virtual s "~TabHost$SavedState;" "getSuperState" "()~Parcelable;"))
        (when (dex-if-nez (dex-iget-object s "~TabHost$SavedState;" "currentTab" "~String;"))
          (java-self "setCurrentTabByTag" this
            (dex-iget-object s "~TabHost$SavedState;" "currentTab" "~String;"))))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:method "lambda$setup$0" "(IZ)V" (tab-index clicked) (:private :synthetic)
    (java-self "setCurrentTab" this tab-index)))
(java-class "~TabHost$OnTabChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~TabHost;")
  (:method "onTabChanged" "(~String;)V" (tab-id) (:public :abstract)))
(java-class "~TabHost$TabContentFactory;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~TabHost;")
  (:method "createTabContent" "(~String;)~View;" (tag) (:public :abstract)))
(java-class "~TabHost$TabSpec;"
  (:super "~Object;" :access (:public) :source t :outer "~TabHost;")
  (:field "this$0" "~TabHost;" (:final :synthetic))
  (:field "tag" "~String;" (:private :final))
  (:field "indicator" "~View;" (:private))
  (:field "content" "~TabHost$ContentStrategy;" (:private))
  (:method "<init>" "(~TabHost;~String;)V" (%outer tag) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "tag" tag))
  (:method "setIndicator" "(~CharSequence;)~TabHost$TabSpec;" (label) (:public)
    (java-return (dex-invoke-virtual this :self "setIndicator" "(~CharSequence;~Drawable;)~TabHost$TabSpec;"
                   label 0)))
  (:method "setIndicator" "(~CharSequence;~Drawable;)~TabHost$TabSpec;" (label icon) (:public)
    (let ((t% (java-new "~TextView;" "(~Context;)V"
                (dex-invoke-virtual (java-field "this$0") "~TabHost;" "getContext" "()~Context;"))))
      (dex-invoke-virtual t% "~TextView;" "setText" "(~CharSequence;)V" label)
      (dex-invoke-virtual t% "~TextView;" "setGravity" "(I)V" (dex-sget "~Gravity;" "CENTER" "I"))
      (when (dex-if-nez icon)
        (dex-invoke-virtual t% "~TextView;" "setCompoundDrawablesWithIntrinsicBounds"
          "(~Drawable;~Drawable;~Drawable;~Drawable;)V" 0 icon 0 0))
      (dex-invoke-virtual t% "~TextView;" "setLayoutParams" "(~ViewGroup$LayoutParams;)V"
        (java-new "~LinearLayout$LayoutParams;" "(IIF)V" 0
          (dex-sget "~ViewGroup$LayoutParams;" "WRAP_CONTENT" "I") (dex-int-to-float 1)))
      (java-set-field "indicator" t%)
      (java-return this)))
  (:method "setIndicator" "(~View;)~TabHost$TabSpec;" (view) (:public)
    (java-set-field "indicator" view)
    (java-return this))
  (:method "setContent" "(I)~TabHost$TabSpec;" (view-id) (:public)
    (let ((v (dex-invoke-virtual
               (dex-iget-object (java-field "this$0") "~TabHost;" "tabContent" "~FrameLayout;")
               "~FrameLayout;" "findViewById" "(I)~View;" view-id)))
      (when (dex-if-eqz v)
        (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                     (java-string "Could not create tab content because could not find view with id "
                       ("I" view-id)))))
      (dex-invoke-virtual v "~View;" "setVisibility" "(I)V" (dex-sget "~View;" "GONE" "I"))
      (java-set-field "content" (java-new "~TabHost$TabSpec$1;" "(~TabHost$TabSpec;~View;)V" this v))
      (java-return this)))
  (:method "setContent" "(~TabHost$TabContentFactory;)~TabHost$TabSpec;" (content-factory) (:public)
    (java-set-field "content"
      (java-new "~TabHost$TabSpec$2;" "(~TabHost$TabSpec;~TabHost$TabContentFactory;)V" this content-factory))
    (java-return this))
  (:method "setContent" "(~Intent;)~TabHost$TabSpec;" (intent) (:public)
    (let ((empty (java-new "~View;" "(~Context;)V"
                   (dex-invoke-virtual (java-field "this$0") "~TabHost;" "getContext" "()~Context;"))))
      (java-set-field "content" (java-new "~TabHost$TabSpec$3;" "(~TabHost$TabSpec;~View;)V" this empty))
      (java-return this)))
  (:get "getTag" "tag"))
(java-class "~TabHost$TabSpec$1;"
  (:super "~Object;" :interfaces ("~TabHost$ContentStrategy;") :source t)
  (:field "this$0" "~TabHost$TabSpec;" (:final :synthetic))
  (:field "val$v" "~View;" (:final :synthetic))
  (:method "<init>" "(~TabHost$TabSpec;~View;)V" (%outer v) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$v" v)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "getContentView" "()~View;" () (:public)
    (dex-invoke-virtual (java-field "val$v") "~View;" "setVisibility" "(I)V" (dex-sget "~View;" "VISIBLE" "I"))
    (java-return (java-field "val$v")))
  (:method "tabClosed" "()V" () (:public)
    (dex-invoke-virtual (java-field "val$v") "~View;" "setVisibility" "(I)V" (dex-sget "~View;" "GONE" "I"))))
(java-class "~TabHost$TabSpec$2;"
  (:super "~Object;" :interfaces ("~TabHost$ContentStrategy;") :source t)
  (:field "this$0" "~TabHost$TabSpec;" (:final :synthetic))
  (:field "val$contentFactory" "~TabHost$TabContentFactory;" (:final :synthetic))
  (:field "view" "~View;" (:private))
  (:method "<init>" "(~TabHost$TabSpec;~TabHost$TabContentFactory;)V" (%outer content-factory) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$contentFactory" content-factory)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "getContentView" "()~View;" () (:public)
    (when (dex-if-eqz (java-field "view"))
      (java-set-field "view" (dex-invoke-interface (java-field "val$contentFactory")
                               "~TabHost$TabContentFactory;" "createTabContent" "(~String;)~View;"
                               (dex-iget-object (java-field "this$0") "~TabHost$TabSpec;" "tag" "~String;"))))
    (dex-invoke-virtual (java-field "view") "~View;" "setVisibility" "(I)V" (dex-sget "~View;" "VISIBLE" "I"))
    (java-return (java-field "view")))
  (:method "tabClosed" "()V" () (:public)
    (when (dex-if-nez (java-field "view"))
      (dex-invoke-virtual (java-field "view") "~View;" "setVisibility" "(I)V" (dex-sget "~View;" "GONE" "I")))))
(java-class "~TabHost$TabSpec$3;"
  (:super "~Object;" :interfaces ("~TabHost$ContentStrategy;") :source t)
  (:field "this$0" "~TabHost$TabSpec;" (:final :synthetic))
  (:field "val$empty" "~View;" (:final :synthetic))
  (:method "<init>" "(~TabHost$TabSpec;~View;)V" (%outer empty) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$empty" empty)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "getContentView" "()~View;" () (:public)
    (dex-invoke-virtual (java-field "val$empty") "~View;" "setVisibility" "(I)V"
      (dex-sget "~View;" "VISIBLE" "I"))
    (java-return (java-field "val$empty")))
  (:method "tabClosed" "()V" () (:public)
    (dex-invoke-virtual (java-field "val$empty") "~View;" "setVisibility" "(I)V"
      (dex-sget "~View;" "GONE" "I"))))
(java-class "~TabHost$ContentStrategy;"
  (:super "~Object;" :access (:private :static :abstract :interface) :source t :outer "~TabHost;")
  (:method "getContentView" "()~View;" () (:public :abstract))
  (:method "tabClosed" "()V" () (:public :abstract)))
(java-class "~TabHost$SavedState;"
  (:super "~View$BaseSavedState;" :access (:static) :source t :outer "~TabHost;")
  (:field "currentTab" "~String;" (:final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~Parcelable;~String;)V" (super-state current-tab) (:constructor)
    (dex-invoke-direct this "~View$BaseSavedState;" "<init>" "(~Parcelable;)V" super-state)
    (java-set-field "currentTab" current-tab))
  (:method "<init>" "(~Parcel;)V" (in) (:constructor)
    (dex-invoke-direct this "~View$BaseSavedState;" "<init>" "(~Parcel;)V" in)
    (java-set-field "currentTab" (dex-invoke-virtual in "~Parcel;" "readString" "()~String;")))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-super this "~View$BaseSavedState;" "writeToParcel" "(~Parcel;I)V" out flags)
    (dex-invoke-virtual out "~Parcel;" "writeString" "(~String;)V" (java-field "currentTab")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~TabHost$SavedState$1;" "()V"))))
(java-class "~TabHost$SavedState$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~TabHost$SavedState;" (in) (:public)
    (java-return (java-new "~TabHost$SavedState;" "(~Parcel;)V" in)))
  (:method "newArray" "(I)[~TabHost$SavedState;" (size) (:public)
    (java-return (dex-new-array "[~TabHost$SavedState;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~TabHost$SavedState;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~TabHost$SavedState;"))
(java-class "~TabWidget;"
  (:super "~LinearLayout;" :access (:public) :source t)
  (:field "selectedTab" "I" (:private))
  (:field "stripEnabled" "Z" (:private))
  (:fields "~Drawable;" (:private) "leftStrip" "rightStrip")
  (:field "selectionChangedListener" "~TabWidget$OnTabSelectionChanged;")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~LinearLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "selectedTab" -1)
    (java-set-field "stripEnabled" 1)
    (dex-invoke-virtual this :self "setOrientation" "(I)V" (dex-sget "~LinearLayout;" "HORIZONTAL" "I")))
  (:method "getChildTabViewAt" "(I)~View;" (index) (:public)
    (java-return (dex-invoke-virtual this :self "getChildAt" "(I)~View;" index)))
  (:method "getTabCount" "()I" () (:public)
    (java-return (dex-invoke-virtual this :self "getChildCount" "()I")))
  (:method "setDividerDrawable" "(~Drawable;)V" (drawable) (:public)
    (dex-invoke-super this "~LinearLayout;" "setDividerDrawable" "(~Drawable;)V" drawable))
  (:method "setDividerDrawable" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setDividerDrawable" "(~Drawable;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:method "setLeftStripDrawable" "(~Drawable;)V" (drawable) (:public)
    (java-set-field "leftStrip" drawable)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "setLeftStripDrawable" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setLeftStripDrawable" "(~Drawable;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:get "getLeftStripDrawable" "leftStrip")
  (:method "setRightStripDrawable" "(~Drawable;)V" (drawable) (:public)
    (java-set-field "rightStrip" drawable)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "setRightStripDrawable" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setRightStripDrawable" "(~Drawable;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getDrawable"
        "(I)~Drawable;" res-id)))
  (:get "getRightStripDrawable" "rightStrip")
  (:method "setStripEnabled" "(Z)V" (strip-enabled) (:public)
    (java-set-field "stripEnabled" strip-enabled)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "isStripEnabled" "stripEnabled")
  (:method "setCurrentTab" "(I)V" (index) (:public)
    (when (or
            (or (dex-if-ltz index) (dex-if-ge index (java-self "getTabCount" this)))
            (dex-if-eq index (java-field "selectedTab")))
      (java-return))
    (when (and
            (dex-if-gez (java-field "selectedTab"))
            (dex-if-lt (java-field "selectedTab") (java-self "getTabCount" this)))
      (dex-invoke-virtual (java-self "getChildTabViewAt" this (java-field "selectedTab")) "~View;"
        "setSelected" "(Z)V" 0))
    (java-set-field "selectedTab" index)
    (dex-invoke-virtual (java-self "getChildTabViewAt" this index) "~View;" "setSelected" "(Z)V" 1))
  (:method "focusCurrentTab" "(I)V" (index) (:public)
    (java-self "setCurrentTab" this index)
    (let ((v (java-self "getChildTabViewAt" this index)))
      (when (dex-if-nez v) (dex-invoke-virtual v "~View;" "requestFocus" "()Z"))))
  (:method "setEnabled" "(Z)V" (enabled) (:public)
    (dex-invoke-super this "~LinearLayout;" "setEnabled" "(Z)V" enabled)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-self "getTabCount" this)) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-self "getChildTabViewAt" this i) "~View;" "setEnabled" "(Z)V" enabled))))
  (:method "onViewAdded" "(~View;)V" (child) (:protected)
    (dex-invoke-super this "~LinearLayout;" "onViewAdded" "(~View;)V" child)
    (dex-invoke-virtual child "~View;" "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual child "~View;" "setClickable" "(Z)V" 1)
    (dex-invoke-virtual child "~View;" "setOnClickListener" "(~View$OnClickListener;)V"
      (dex-invoke-custom "~View$OnClickListener;" "onClick" "(~View;)V"
        (:invoke-direct :self "lambda$onViewAdded$0" "(~View;)V") this)))
  (:method "removeAllViews" "()V" () (:public)
    (dex-invoke-super this "~LinearLayout;" "removeAllViews" "()V")
    (java-set-field "selectedTab" -1))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:method "lambda$onViewAdded$0" "(~View;)V" (v) (:private :synthetic)
    (when (dex-if-nez (java-field "selectionChangedListener"))
      (dex-invoke-interface (java-field "selectionChangedListener") "~TabWidget$OnTabSelectionChanged;"
        "onTabSelectionChanged" "(IZ)V" (dex-invoke-virtual this :self "indexOfChild" "(~View;)I" v) 1))))
(java-class "~TabWidget$OnTabSelectionChanged;"
  (:super "~Object;" :access (:static :abstract :interface) :source t :outer "~TabWidget;")
  (:method "onTabSelectionChanged" "(IZ)V" (tab-index clicked) (:public :abstract)))
(java-class "~TextView;"
  (:super "~View;" :access (:public) :source t)
  (:consts ("AUTO_SIZE_TEXT_TYPE_NONE" 0) ("AUTO_SIZE_TEXT_TYPE_UNIFORM" 1))
  (:field "NO_FILTERS" "[~InputFilter;" (:private :static :final))
  (:field "APPEARANCE_ATTRS" "[I" (:private :static :final))
  (:fields "~CharSequence;" (:private) "text" "hint")
  (:field "paint" "~TextPaint;" (:private :final))
  (:field "layout" "~Layout;" (:private))
  (:fields "~ColorStateList;" (:private) "textColors" "hintColors" "linkColors")
  (:fields "I" (:private) "gravity" "maxLines" "minLines" "maxWidth")
  (:fields "Z" (:private) "singleLine" "allCaps" "includePad" "linksClickable" "horizontallyScrolling")
  (:field "ellipsize" "~TextUtils$TruncateAt;" (:private))
  (:fields "F" (:private) "spacingAdd" "spacingMult")
  (:fields "I" (:private) "breakStrategy" "hyphenationFrequency" "justificationMode" "highlightColor")
  (:field "filters" "[~InputFilter;" (:private))
  (:field "transformation" "~TransformationMethod;" (:private))
  (:field "keyListener" "~KeyListener;" (:private))
  (:fields "I" (:private) "inputType" "imeOptions")
  (:field "editorActionListener" "~TextView$OnEditorActionListener;" (:private))
  (:field "listeners" "~ArrayList;" (:private))
  (:field "editableFactory" "~Editable$Factory;" (:private))
  (:field "spannableFactory" "~Spannable$Factory;" (:private))
  (:field "compound" "[~Drawable;" (:private :final))
  (:field "drawablePadding" "I" (:private))
  (:field "compoundTint" "~ColorStateList;" (:private))
  (:field "compoundTintMode" "~PorterDuff$Mode;" (:private))
  (:fields "I" (:private) "autoSizeType" "autoSizeGranularity")
  (:field "autoSizes" "[I" (:private))
  (:field "textLocale" "~Locale;" (:private))
  (:field "selectionCallback" "Landroid/view/ActionMode$Callback;" (:private))
  (:field "textClassifier" "~TextClassifier;" (:private))
  (:field "fontVariation" "~String;" (:private))
  (:field "stateListAnimator" "Landroid/animation/StateListAnimator;" (:private))
  (:field "batchDepth" "I" (:private))
  (:field "TEXT_VIEW_STYLE" "I" (:private :static :final) 16842884)
  (:field "TEXT_ATTRS" "[I" (:private :static :final))
  (:field "showSoftInputOnFocus" "Z" (:private))
  (:field "imeActionLabel" "~CharSequence;" (:private))
  (:field "imeActionId" "I" (:private))
  (:field "privateImeOptions" "~String;" (:private))
  (:field "selectAllOnFocus" "Z" (:private))
  (:field "movementMethod" "~MovementMethod;" (:private))
  (:fields "I" (:private) "minWidth" "minHeight" "minEms" "maxEms" "maxHeight" "marqueeRepeatLimit")
  (:field "cursorDrawable" "~Drawable;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;)V" context)
    (java-set-field "text" (dex-const-string ""))
    (java-set-field "paint" (java-new "~TextPaint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "textColors"
      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" -16777216))
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "TOP" "I") (dex-sget "~Gravity;" "START" "I")))
    (java-set-field "maxLines" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "includePad" 1)
    (java-set-field "linksClickable" 1)
    (java-set-field "spacingMult" (dex-int-to-float 1))
    (java-set-field "highlightColor" 1714664933)
    (java-set-field "filters" (java-sget "NO_FILTERS"))
    (java-set-field "inputType" (dex-sget "~InputType;" "TYPE_NULL" "I"))
    (java-set-field "imeOptions" (dex-sget "~EditorInfo;" "IME_NULL" "I"))
    (java-set-field "editableFactory"
      (dex-invoke-static "~Editable$Factory;" "getInstance" "()~Editable$Factory;"))
    (java-set-field "spannableFactory"
      (dex-invoke-static "~Spannable$Factory;" "getInstance" "()~Spannable$Factory;"))
    (java-set-field "compound" (dex-new-array "[~Drawable;" 4))
    (java-set-field "autoSizeType" (java-sget "AUTO_SIZE_TEXT_TYPE_NONE"))
    (java-set-field "autoSizeGranularity" -1)
    (java-set-field "autoSizes" (dex-new-array "[I" 0))
    (java-set-field "showSoftInputOnFocus" 1)
    (java-set-field "maxEms" -1)
    (java-set-field "maxHeight" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "marqueeRepeatLimit" 3)
    (java-self "defaults" this context))
  (:method "defaults" "(~Context;)V" (context) (:private)
    (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextSize" "(F)V"
      (dex-mul-float (dex-int-to-float 14)
        (dex-iget
          (dex-invoke-virtual (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
            "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;") "~DisplayMetrics;" "scaledDensity" "F")))
    (let* ((%object-1 (java-field "paint")))
      (dex-iput %object-1 "~TextPaint;" "density" "F"
        (dex-iget
          (dex-invoke-virtual (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
            "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;") "~DisplayMetrics;" "density" "F"))))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs
      (java-sget "TEXT_VIEW_STYLE")))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~View;" "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr
      def-style-res)
    (java-set-field "text" (dex-const-string ""))
    (java-set-field "paint" (java-new "~TextPaint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "textColors"
      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" -16777216))
    (java-set-field "gravity" (dex-or-int (dex-sget "~Gravity;" "TOP" "I") (dex-sget "~Gravity;" "START" "I")))
    (java-set-field "maxLines" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "includePad" 1)
    (java-set-field "linksClickable" 1)
    (java-set-field "spacingMult" (dex-int-to-float 1))
    (java-set-field "highlightColor" 1714664933)
    (java-set-field "filters" (java-sget "NO_FILTERS"))
    (java-set-field "inputType" (dex-sget "~InputType;" "TYPE_NULL" "I"))
    (java-set-field "imeOptions" (dex-sget "~EditorInfo;" "IME_NULL" "I"))
    (java-set-field "editableFactory"
      (dex-invoke-static "~Editable$Factory;" "getInstance" "()~Editable$Factory;"))
    (java-set-field "spannableFactory"
      (dex-invoke-static "~Spannable$Factory;" "getInstance" "()~Spannable$Factory;"))
    (java-set-field "compound" (dex-new-array "[~Drawable;" 4))
    (java-set-field "autoSizeType" (java-sget "AUTO_SIZE_TEXT_TYPE_NONE"))
    (java-set-field "autoSizeGranularity" -1)
    (java-set-field "autoSizes" (dex-new-array "[I" 0))
    (java-set-field "showSoftInputOnFocus" 1)
    (java-set-field "maxEms" -1)
    (java-set-field "maxHeight" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "marqueeRepeatLimit" 3)
    (java-self "defaults" this context)
    (when (dex-if-nez attrs) (java-self "attributes" this context attrs def-style-attr def-style-res)))
  (:method "attributes" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res) (:private)
    (let ((a (dex-invoke-virtual context "~Context;" "obtainStyledAttributes"
               "(~AttributeSet;[III)~TypedArray;" attrs (java-sget "TEXT_ATTRS") def-style-attr def-style-res)))
      (dex-try
        (let ((appearance (dex-invoke-virtual a "~TypedArray;" "getResourceId" "(II)I" 0 0)))
          (when (dex-if-nez appearance)
            (dex-invoke-virtual this :self "setTextAppearance" "(~Context;I)V" context appearance))
          (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 3))
            (java-self "setRawTextSize" this
              (dex-int-to-float (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 3
                                  (dex-float-to-int (java-self "getTextSize" this))))))
          (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 4))
            (let ((c (dex-invoke-virtual a "~TypedArray;" "getColorStateList" "(I)~ColorStateList;" 4)))
              (when (dex-if-nez c) (dex-invoke-virtual this :self "setTextColor" "(~ColorStateList;)V" c))))
          (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 2))
            (dex-invoke-virtual this :self "setHint" "(~CharSequence;)V"
              (dex-invoke-virtual a "~TypedArray;" "getText" "(I)~CharSequence;" 2)))
          (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 1))
            (dex-invoke-virtual this :self "setText" "(~CharSequence;)V"
              (dex-invoke-virtual a "~TypedArray;" "getText" "(I)~CharSequence;" 1))))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))))
  (:method "setText" "(~CharSequence;)V" (text) (:public)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;~TextView$BufferType;)V" text
      (dex-sget-object "~TextView$BufferType;" "NORMAL" "~TextView$BufferType;")))
  (:method "setTextKeepState" "(~CharSequence;)V" (text) (:public :final)
    (dex-invoke-virtual this :self "setTextKeepState" "(~CharSequence;~TextView$BufferType;)V" text
      (dex-sget-object "~TextView$BufferType;" "NORMAL" "~TextView$BufferType;")))
  (:method "setTextKeepState" "(~CharSequence;~TextView$BufferType;)V" (text type) (:public :final)
    :form
    (let ((s 0))
      (block method
        (let ((start (java-self "getSelectionStart" this)))
          (let ((end (java-self "getSelectionEnd" this)))
            (dex-invoke-virtual this :self "setText" "(~CharSequence;~TextView$BufferType;)V" text type)
            (when (and
                    (or (dex-if-gez start) (dex-if-gez end))
                    (java-instance s "~Spannable;" (java-field "text")))
              (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;II)V" s
                (dex-invoke-static "~Math;" "max" "(II)I" 0
                  (dex-invoke-static "~Math;" "min" "(II)I" start
                    (dex-invoke-interface s "~Spannable;" "length" "()I")))
                (dex-invoke-static "~Math;" "max" "(II)I" 0
                  (dex-invoke-static "~Math;" "min" "(II)I" end
                    (dex-invoke-interface s "~Spannable;" "length" "()I"))))))))))
  (:set "setShowSoftInputOnFocus" "showSoftInputOnFocus" show (:public :final))
  (:get "getShowSoftInputOnFocus" "showSoftInputOnFocus" (:public :final))
  (:method "setText" "(~CharSequence;~TextView$BufferType;)V" (text type) (:public)
    :form
    (let ((e-2 0))
      (block method
        (when (dex-if-eqz text) (setq text (dex-const-string "")))
        (java-for-each (f "[~InputFilter;" (java-field "filters"))
          (let ((out (dex-invoke-interface f "~InputFilter;" "filter"
                       "(~CharSequence;II~Spanned;II)~CharSequence;" text 0
                       (dex-invoke-interface text "~CharSequence;" "length" "()I")
                       (java-new "Landroid/text/SpannableStringBuilder;" "()V") 0 0)))
            (when (dex-if-nez out) (setq text out))))
        (let ((old (java-field "text")))
          (let ((old-length (dex-invoke-interface old "~CharSequence;" "length" "()I")))
            (java-self "sendBeforeTextChanged" this old 0 old-length
              (dex-invoke-interface text "~CharSequence;" "length" "()I"))
            (if (or
                  (or
                    (dex-if-eq type (dex-sget-object "~TextView$BufferType;" "EDITABLE"
                                      "~TextView$BufferType;"))
                    (dex-if-nez (java-self "getDefaultEditable" this)))
                  (dex-if-nez (java-field "keyListener")))
              (let ((e (dex-invoke-virtual (java-field "editableFactory") "~Editable$Factory;" "newEditable"
                         "(~CharSequence;)~Editable;" text)))
                (dex-invoke-interface e "~Editable;" "setFilters" "([~InputFilter;)V" (java-field "filters"))
                (dex-invoke-interface e "~Editable;" "setSpan" "(~Object;III)V"
                  (java-new "~TextView$ChangeWatcher;" "(~TextView;)V" this) 0
                  (dex-invoke-interface e "~Editable;" "length" "()I")
                  (dex-or-int (dex-sget "~Spanned;" "SPAN_INCLUSIVE_INCLUSIVE" "I")
                    (dex-shl-int 100 (dex-sget "~Spanned;" "SPAN_PRIORITY_SHIFT" "I"))))
                (setq text e))
              (when (dex-if-eq type (dex-sget-object "~TextView$BufferType;" "SPANNABLE"
                                      "~TextView$BufferType;"))
                (setq text (dex-invoke-virtual (java-field "spannableFactory") "~Spannable$Factory;"
                             "newSpannable" "(~CharSequence;)~Spannable;" text))))
            (java-set-field "text" text)
            (java-self "textChanged" this)
            (java-self "sendOnTextChanged" this text 0 old-length
              (dex-invoke-interface text "~CharSequence;" "length" "()I"))
            (java-self "sendAfterTextChanged" this (if (java-instance e-2 "~Editable;" text) e-2 0)))))))
  (:method "setText" "([CII)V" (text start len) (:public :final)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V"
      (java-new "~String;" "([CII)V" text start len)))
  (:method "setText" "(I)V" (resid) (:public :final)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getText"
        "(I)~CharSequence;" resid)))
  (:method "setText" "(I~TextView$BufferType;)V" (resid type) (:public :final)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;~TextView$BufferType;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getText"
        "(I)~CharSequence;" resid) type))
  (:get "getText" "text")
  (:delegate-i "length" "()I" () "text")
  (:method "getEditableText" "()~Editable;" () (:public)
    :form
    (let ((e 0)) (block method (java-return (if (java-instance e "~Editable;" (java-field "text")) e 0)))))
  (:method "getDefaultEditable" "()Z" () (:protected) (java-return 0))
  (:method "setEditableFactory" "(~Editable$Factory;)V" (factory) (:public :final)
    (java-set-field "editableFactory" factory)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" (java-field "text")))
  (:method "setSpannableFactory" "(~Spannable$Factory;)V" (factory) (:public :final)
    (java-set-field "spannableFactory" factory)
    (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" (java-field "text")))
  (:method "textChanged" "()V" () (:private)
    (java-set-field "layout" 0)
    (dex-invoke-virtual this :self "requestLayout" "()V")
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "setTextAlignment" "(I)V" (text-alignment) (:public)
    (dex-invoke-super this "~View;" "setTextAlignment" "(I)V" text-alignment)
    (java-self "textChanged" this))
  (:method "setHint" "(~CharSequence;)V" (hint) (:public :final)
    (java-set-field "hint" hint)
    (when (dex-if-eqz (dex-invoke-interface (java-field "text") "~CharSequence;" "length" "()I"))
      (java-self "textChanged" this)))
  (:method "setHint" "(I)V" (resid) (:public :final)
    (dex-invoke-virtual this :self "setHint" "(~CharSequence;)V"
      (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;" "getText"
        "(I)~CharSequence;" resid)))
  (:get "getHint" "hint")
  (:method "addTextChangedListener" "(~TextWatcher;)V" (watcher) (:public)
    (when (dex-if-eqz (java-field "listeners")) (java-set-field "listeners" (java-new "~ArrayList;" "()V")))
    (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "add" "(~Object;)Z" watcher))
  (:method "removeTextChangedListener" "(~TextWatcher;)V" (watcher) (:public)
    (when (dex-if-nez (java-field "listeners"))
      (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "remove" "(~Object;)Z" watcher)))
  (:method "watchers" "()[~TextWatcher;" () (:private)
    (java-return (if (dex-if-eqz (java-field "listeners"))
                   (dex-new-array "[~TextWatcher;" 0)
                   (dex-check-cast "[~TextWatcher;"
                     (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "toArray"
                       "([~Object;)[~Object;" (dex-new-array "[~TextWatcher;" 0))))))
  (:method "sendBeforeTextChanged" "(~CharSequence;III)V" (s start before after) (:private)
    (java-for-each (w "[~TextWatcher;" (java-self "watchers" this))
      (dex-invoke-interface w "~TextWatcher;" "beforeTextChanged" "(~CharSequence;III)V" s start before after)))
  (:method "sendOnTextChanged" "(~CharSequence;III)V" (s start before after) (:private)
    (java-self "onTextChanged" this s start before after)
    (java-for-each (w "[~TextWatcher;" (java-self "watchers" this))
      (dex-invoke-interface w "~TextWatcher;" "onTextChanged" "(~CharSequence;III)V" s start before after)))
  (:method "sendAfterTextChanged" "(~Editable;)V" (s) (:private)
    (when (dex-if-nez s)
      (java-for-each (w "[~TextWatcher;" (java-self "watchers" this))
        (dex-invoke-interface w "~TextWatcher;" "afterTextChanged" "(~Editable;)V" s))))
  (:method "onTextChanged" "(~CharSequence;III)V" (text start length-before length-after) (:protected))
  (:method "beginBatchEdit" "()V" () (:public)
    (java-set-field "batchDepth" (dex-add-int (java-field "batchDepth") 1)))
  (:method "endBatchEdit" "()V" () (:public)
    (when (dex-if-gtz (java-field "batchDepth"))
      (java-set-field "batchDepth" (dex-sub-int (java-field "batchDepth") 1))))
  (:method "getSelectionStart" "()I" () (:public)
    (java-return (dex-invoke-static "~Selection;" "getSelectionStart" "(~CharSequence;)I" (java-field "text"))))
  (:method "getSelectionEnd" "()I" () (:public)
    (java-return (dex-invoke-static "~Selection;" "getSelectionEnd" "(~CharSequence;)I" (java-field "text"))))
  (:method "hasSelection" "()Z" () (:public)
    (let ((s (java-self "getSelectionStart" this)))
      (let ((e (java-self "getSelectionEnd" this))) (java-return (b2i (and (dex-if-gez s) (dex-if-ne s e)))))))
  (:method "onTextContextMenuItem" "(I)Z" (id) (:public)
    :form
    (let ((s 0))
      (block method
        (when (and (dex-if-eq id 16908319) (java-instance s "~Spannable;" (java-field "text")))
          (progn
            (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;II)V" s 0
              (dex-invoke-interface s "~Spannable;" "length" "()I"))
            (java-return 1)))
        (java-return 0))))
  (:set "setCustomSelectionActionModeCallback" "selectionCallback" action-mode-callback)
  (:get "getCustomSelectionActionModeCallback" "selectionCallback")
  (:method "setHighlightColor" "(I)V" (color) (:public)
    (java-set-field "highlightColor" color)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getHighlightColor" "highlightColor")
  (:set "setTextClassifier" "textClassifier" text-classifier)
  (:method "getTextClassifier" "()~TextClassifier;" () (:public)
    (java-return (if (dex-if-nez (java-field "textClassifier"))
                   (java-field "textClassifier")
                   (dex-sget-object "~TextClassifier;" "NO_OP" "~TextClassifier;"))))
  (:method "setInputType" "(I)V" (type) (:public)
    (java-set-field "inputType" type)
    (let ((multi-line (b2i (dex-if-eq
                             (dex-and-int type (dex-or-int (dex-sget "~InputType;" "TYPE_MASK_CLASS" "I")
                                                 (dex-sget "~InputType;" "TYPE_TEXT_FLAG_MULTI_LINE" "I")))
                             (dex-or-int (dex-sget "~InputType;" "TYPE_CLASS_TEXT" "I")
                               (dex-sget "~InputType;" "TYPE_TEXT_FLAG_MULTI_LINE" "I"))))))
      (when (dex-if-eq (dex-and-int type (dex-sget "~InputType;" "TYPE_MASK_CLASS" "I"))
              (dex-sget "~InputType;" "TYPE_CLASS_TEXT" "I"))
        (java-set-field "singleLine" (b2i (not (dex-if-nez multi-line)))))
      (java-self "textChanged" this)))
  (:set "setRawInputType" "inputType" type)
  (:get "getInputType" "inputType")
  (:set "setImeOptions" "imeOptions" ime-options)
  (:get "getImeOptions" "imeOptions")
  (:method "setImeActionLabel" "(~CharSequence;I)V" (label action-id) (:public)
    (java-set-field "imeActionLabel" label)
    (java-set-field "imeActionId" action-id))
  (:get "getImeActionLabel" "imeActionLabel")
  (:get "getImeActionId" "imeActionId")
  (:set "setPrivateImeOptions" "privateImeOptions" type)
  (:get "getPrivateImeOptions" "privateImeOptions")
  (:set "setSelectAllOnFocus" "selectAllOnFocus" select-all-on-focus)
  (:method "onFocusChanged" "(ZI~Rect;)V" (focused direction previously-focused-rect) (:protected)
    :form
    (let ((s 0))
      (block method
        (dex-invoke-super this "~View;" "onFocusChanged" "(ZI~Rect;)V" focused direction
          previously-focused-rect)
        (when (and
                (and (dex-if-nez focused) (dex-if-nez (java-field "selectAllOnFocus")))
                (java-instance s "~Spannable;" (java-field "text")))
          (dex-invoke-static "~Selection;" "setSelection" "(~Spannable;II)V" s 0
            (dex-invoke-interface s "~Spannable;" "length" "()I"))))))
  (:set "setOnEditorActionListener" "editorActionListener" l)
  (:method "onEditorAction" "(I)V" (action-code) (:public)
    (when (and
            (dex-if-nez (java-field "editorActionListener"))
            (dex-if-nez (dex-invoke-interface (java-field "editorActionListener")
                          "~TextView$OnEditorActionListener;" "onEditorAction" "(~TextView;I~KeyEvent;)Z" this
                          action-code 0)))
      (java-return))
    (if (dex-if-eq action-code (dex-sget "~EditorInfo;" "IME_ACTION_NEXT" "I"))
      (let ((v (dex-invoke-virtual this :self "focusSearch" "(I)~View;"
                 (dex-sget "~View;" "FOCUS_FORWARD" "I"))))
        (when (dex-if-nez v)
          (dex-invoke-virtual v "~View;" "requestFocus" "(I)Z" (dex-sget "~View;" "FOCUS_FORWARD" "I"))))
      (when (dex-if-eq action-code (dex-sget "~EditorInfo;" "IME_ACTION_DONE" "I"))
        (dex-invoke-virtual this :self "clearFocus" "()V"))))
  (:method "setKeyListener" "(~KeyListener;)V" (input) (:public)
    (java-set-field "keyListener" input)
    (when (and (dex-if-nez input) (not (dex-if-nez (dex-instance-of (java-field "text") "~Editable;"))))
      (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" (java-field "text")))
    (java-set-field "inputType"
      (if (dex-if-nez input)
        (dex-invoke-interface input "~KeyListener;" "getInputType" "()I")
        (dex-sget "~InputType;" "TYPE_NULL" "I")))
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" (b2i (dex-if-nez input)))
    (dex-invoke-virtual this :self "setFocusableInTouchMode" "(Z)V" (b2i (dex-if-nez input))))
  (:get "getKeyListener" "keyListener" (:public :final))
  (:method "setFilters" "([~InputFilter;)V" (filters) (:public)
    :form
    (let ((e 0))
      (block method
        (when (dex-if-eqz filters) (dex-throw (java-new "~IllegalArgumentException;" "()V")))
        (java-set-field "filters" filters)
        (when (java-instance e "~Editable;" (java-field "text"))
          (dex-invoke-interface e "~Editable;" "setFilters" "([~InputFilter;)V" filters)))))
  (:get "getFilters" "filters")
  (:method "onKeyDown" "(I~KeyEvent;)Z" (key-code event) (:public)
    :form
    (let ((e 0))
      (block method
        (when (or
                (or
                  (not (java-instance e "~Editable;" (java-field "text")))
                  (not (dex-if-nez (dex-invoke-virtual this :self "isEnabled" "()Z"))))
                (not (or
                       (dex-if-nez (java-self "getDefaultEditable" this))
                       (dex-if-nez (java-field "keyListener")))))
          (java-return (dex-invoke-super this "~View;" "onKeyDown" "(I~KeyEvent;)Z" key-code event)))
        (let ((a (dex-invoke-static "~Selection;" "getSelectionStart" "(~CharSequence;)I" e)))
          (let ((b (dex-invoke-static "~Selection;" "getSelectionEnd" "(~CharSequence;)I" e)))
            (when (dex-if-ltz a) (setq a (setq b (dex-invoke-interface e "~Editable;" "length" "()I"))))
            (let ((start (dex-invoke-static "~Math;" "min" "(II)I" a b)))
              (let ((end (dex-invoke-static "~Math;" "max" "(II)I" a b)))
                (when (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_DEL" "I"))
                  (progn
                    (when (and (dex-if-eq start end) (dex-if-gtz start))
                      (setq start (dex-invoke-static "~Character;" "offsetByCodePoints" "(~CharSequence;II)I"
                                    e start -1)))
                    (when (dex-if-ne start end)
                      (dex-invoke-interface e "~Editable;" "delete" "(II)~Editable;" start end))
                    (java-return 1)))
                (when (or
                        (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_ENTER" "I"))
                        (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_NUMPAD_ENTER" "I")))
                  (when (dex-if-nez (java-field "singleLine"))
                    (let ((action (dex-and-int (java-field "imeOptions")
                                    (dex-sget "~EditorInfo;" "IME_MASK_ACTION" "I"))))
                      (java-self "onEditorAction" this
                        (if (dex-if-eq action (dex-sget "~EditorInfo;" "IME_ACTION_UNSPECIFIED" "I"))
                          (dex-sget "~EditorInfo;" "IME_ACTION_DONE" "I")
                          action))
                      (java-return 1))))
                (let ((c (dex-invoke-virtual event "~KeyEvent;" "getUnicodeChar" "()I")))
                  (when (dex-if-eqz c)
                    (java-return (dex-invoke-super this "~View;" "onKeyDown" "(I~KeyEvent;)Z" key-code event)))
                  (dex-invoke-interface e "~Editable;" "replace" "(II~CharSequence;)~Editable;" start end
                    (java-new "~String;" "([C)V" (dex-invoke-static "~Character;" "toChars" "(I)[C" c)))
                  (java-return 1)))))))))
  (:method "setTextColor" "(I)V" (color) (:public)
    (dex-invoke-virtual this :self "setTextColor" "(~ColorStateList;)V"
      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" color)))
  (:method "setTextColor" "(~ColorStateList;)V" (colors) (:public)
    (when (dex-if-eqz colors) (dex-throw (java-new "~NullPointerException;" "()V")))
    (java-set-field "textColors" colors)
    (java-self "updateTextColor" this))
  (:get "getTextColors" "textColors" (:public :final))
  (:method "getCurrentTextColor" "()I" () (:public :final)
    (java-return (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getColor" "()I")))
  (:method "setHintTextColor" "(I)V" (color) (:public :final)
    (java-set-field "hintColors" (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" color))
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:method "setHintTextColor" "(~ColorStateList;)V" (colors) (:public :final)
    (java-set-field "hintColors" colors)
    (dex-invoke-virtual this :self "invalidate" "()V"))
  (:get "getHintTextColors" "hintColors" (:public :final))
  (:method "setLinkTextColor" "(I)V" (color) (:public :final)
    (dex-invoke-virtual this :self "setLinkTextColor" "(~ColorStateList;)V"
      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" color)))
  (:method "setLinkTextColor" "(~ColorStateList;)V" (colors) (:public :final)
    (java-set-field "linkColors" colors)
    (java-self "updateTextColor" this))
  (:get "getLinkTextColors" "linkColors" (:public :final))
  (:method "updateTextColor" "()V" () (:private)
    (let ((state (dex-invoke-virtual this :self "getDrawableState" "()[I")))
      (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setColor" "(I)V"
        (dex-invoke-virtual (java-field "textColors") "~ColorStateList;" "getColorForState" "([II)I" state
          (dex-invoke-virtual (java-field "textColors") "~ColorStateList;" "getDefaultColor" "()I")))
      (when (dex-if-nez (java-field "linkColors"))
        (let* ((%object-1 (java-field "paint")))
          (dex-iput %object-1 "~TextPaint;" "linkColor" "I"
            (dex-invoke-virtual (java-field "linkColors") "~ColorStateList;" "getColorForState" "([II)I" state
              (dex-invoke-virtual (java-field "linkColors") "~ColorStateList;" "getDefaultColor" "()I")))))
      (let* ((%object-2 (java-field "paint")))
        (dex-iput-object %object-2 "~TextPaint;" "drawableState" "[I" state))
      (dex-invoke-virtual this :self "invalidate" "()V")))
  (:method "drawableStateChanged" "()V" () (:protected)
    (dex-invoke-super this "~View;" "drawableStateChanged" "()V")
    (when (dex-if-nez (java-field "textColors")) (java-self "updateTextColor" this))
    (let ((state (dex-invoke-virtual this :self "getDrawableState" "()[I")))
      (when (dex-if-nez (java-field "compound"))
        (java-for-each (d "[~Drawable;" (java-field "compound"))
          (when (and (dex-if-nez d) (dex-if-nez (dex-invoke-virtual d "~Drawable;" "isStateful" "()Z")))
            (dex-invoke-virtual d "~Drawable;" "setState" "([I)Z" state))))))
  (:method "setTextSize" "(F)V" (size) (:public)
    (dex-invoke-virtual this :self "setTextSize" "(IF)V" (dex-sget "~TypedValue;" "COMPLEX_UNIT_SP" "I") size))
  (:method "setTextSize" "(IF)V" (unit size) (:public)
    (java-self "setRawTextSize" this
      (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F" unit size
        (dex-invoke-virtual (dex-invoke-virtual this :self "getResources" "()~Resources;") "~Resources;"
          "getDisplayMetrics" "()~DisplayMetrics;"))))
  (:method "setRawTextSize" "(F)V" (px) (:private)
    (when (dex-if-nez (dex-cmpl-float px (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getTextSize"
                                           "()F")))
      (progn
        (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextSize" "(F)V" px)
        (java-self "textChanged" this))))
  (:delegate "getTextSize" "()F" () "paint")
  (:get "getPaint" "paint")
  (:method "getPaintFlags" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getFlags" "()I")))
  (:method "setPaintFlags" "(I)V" (flags) (:public)
    (when (dex-if-eq (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getFlags" "()I") flags)
      (java-return))
    (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setFlags" "(I)V" flags)
    (java-self "textChanged" this))
  (:get "getLayout" "layout" (:public :final))
  (:method "setTypeface" "(~Typeface;)V" (tf) (:public)
    (when (dex-if-ne (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getTypeface" "()~Typeface;") tf)
      (progn
        (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTypeface" "(~Typeface;)~Typeface;" tf)
        (java-self "textChanged" this))))
  (:method "setTypeface" "(~Typeface;I)V" (tf style) (:public)
    (when (dex-if-lez style)
      (progn
        (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setFakeBoldText" "(Z)V" 0)
        (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextSkewX" "(F)V" (dex-int-to-float 0))
        (dex-invoke-virtual this :self "setTypeface" "(~Typeface;)V" tf)
        (java-return)))
    (setq tf (if (dex-if-eqz tf)
               (dex-invoke-static "~Typeface;" "defaultFromStyle" "(I)~Typeface;" style)
               (dex-invoke-static "~Typeface;" "create" "(~Typeface;I)~Typeface;" tf style)))
    (dex-invoke-virtual this :self "setTypeface" "(~Typeface;)V" tf)
    (let ((need (dex-and-int style (dex-not-int (if (dex-if-nez tf)
                                                  (dex-invoke-virtual tf "~Typeface;" "getStyle" "()I")
                                                  0)))))
      (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setFakeBoldText" "(Z)V"
        (b2i (dex-if-nez (dex-and-int need (dex-sget "~Typeface;" "BOLD" "I")))))
      (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextSkewX" "(F)V"
        (if (dex-if-nez (dex-and-int need (dex-sget "~Typeface;" "ITALIC" "I")))
          (dex-neg-float (dex-const-float #x3E800000))
          (dex-int-to-float 0)))))
  (:delegate "getTypeface" "()~Typeface;" () "paint")
  (:method "setFontVariationSettings" "(~String;)Z" (font-variation-settings) (:public)
    (java-set-field "fontVariation" font-variation-settings)
    (java-return (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setFontVariationSettings"
                   "(~String;)Z" font-variation-settings)))
  (:get "getFontVariationSettings" "fontVariation")
  (:method "setTextAppearance" "(I)V" (res-id) (:public)
    (dex-invoke-virtual this :self "setTextAppearance" "(~Context;I)V"
      (dex-invoke-virtual this :self "getContext" "()~Context;") res-id))
  (:method "setTextAppearance" "(~Context;I)V" (context res-id) (:public)
    (let ((a (dex-invoke-virtual context "~Context;" "obtainStyledAttributes" "(I[I)~TypedArray;" res-id
               (java-sget "APPEARANCE_ATTRS"))))
      (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 0))
        (java-self "setRawTextSize" this
          (dex-int-to-float (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 0
                              (dex-float-to-int (java-self "getTextSize" this))))))
      (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 1))
        (dex-invoke-virtual this :self "setTypeface" "(~Typeface;I)V" (java-self "getTypeface" this)
          (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 1 (dex-sget "~Typeface;" "NORMAL" "I"))))
      (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 2))
        (let ((c (dex-invoke-virtual a "~TypedArray;" "getColorStateList" "(I)~ColorStateList;" 2)))
          (when (dex-if-nez c) (dex-invoke-virtual this :self "setTextColor" "(~ColorStateList;)V" c))))
      (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 3))
        (java-self "setAllCaps" this (dex-invoke-virtual a "~TypedArray;" "getBoolean" "(IZ)Z" 3 0)))
      (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
  (:method "setAllCaps" "(Z)V" (all-caps) (:public)
    (java-set-field "allCaps" all-caps)
    (java-self "textChanged" this))
  (:get "isAllCaps" "allCaps")
  (:method "setTransformationMethod" "(~TransformationMethod;)V" (method) (:public :final)
    (java-set-field "transformation" method)
    (java-self "textChanged" this))
  (:get "getTransformationMethod" "transformation" (:public :final))
  (:method "setTextLocale" "(~Locale;)V" (locale) (:public)
    (java-set-field "textLocale" locale)
    (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextLocale" "(~Locale;)V" locale)
    (java-self "textChanged" this))
  (:method "setTextLocales" "(~LocaleList;)V" (locales) (:public)
    (java-set-field "textLocale"
      (if (and (dex-if-nez locales) (dex-if-gtz (dex-invoke-virtual locales "~LocaleList;" "size" "()I")))
        (dex-invoke-virtual locales "~LocaleList;" "get" "(I)~Locale;" 0)
        0))
    (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextLocales" "(~LocaleList;)V" locales)
    (java-self "textChanged" this))
  (:method "getTextLocale" "()~Locale;" () (:public)
    (java-return (if (dex-if-nez (java-field "textLocale"))
                   (java-field "textLocale")
                   (dex-invoke-static "~Locale;" "getDefault" "()~Locale;"))))
  (:method "getTextLocales" "()~LocaleList;" () (:public)
    (java-return (java-new "~LocaleList;" "([~Locale;)V"
                   (java-array "[~Locale;" (java-self "getTextLocale" this)))))
  (:method "getTextDirectionHeuristic" "()~TextDirectionHeuristic;" () (:public)
    (java-return (dex-sget-object "Landroid/text/TextDirectionHeuristics;" "FIRSTSTRONG_LTR"
                   "~TextDirectionHeuristic;")))
  (:method "getTextMetricsParams" "()~PrecomputedText$Params;" () (:public)
    (java-return (dex-invoke-virtual
                   (java-new "Landroid/text/PrecomputedText$Params$Builder;" "(~TextPaint;)V"
                     (java-field "paint")) "Landroid/text/PrecomputedText$Params$Builder;" "build"
                   "()~PrecomputedText$Params;")))
  (:set "setMovementMethod" "movementMethod" movement (:public :final))
  (:get "getMovementMethod" "movementMethod" (:public :final))
  (:set "setLinksClickable" "linksClickable" whether (:public :final))
  (:get "getLinksClickable" "linksClickable" (:public :final))
  (:set "setStateListAnimator" "stateListAnimator" state-list-animator)
  (:get "getStateListAnimator" "stateListAnimator")
  (:method "setGravity" "(I)V" (gravity) (:public)
    (when (dex-if-eqz (dex-and-int gravity (dex-sget "~Gravity;" "RELATIVE_HORIZONTAL_GRAVITY_MASK" "I")))
      (setq gravity (dex-or-int gravity (dex-sget "~Gravity;" "START" "I"))))
    (when (dex-if-eqz (dex-and-int gravity (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I")))
      (setq gravity (dex-or-int gravity (dex-sget "~Gravity;" "TOP" "I"))))
    (when (dex-if-ne gravity (java-field "gravity"))
      (progn (java-set-field "gravity" gravity) (java-self "textChanged" this))))
  (:get "getGravity" "gravity")
  (:method "setSingleLine" "()V" () (:public) (dex-invoke-virtual this :self "setSingleLine" "(Z)V" 1))
  (:method "setSingleLine" "(Z)V" (single-line) (:public)
    (java-set-field "singleLine" single-line)
    (if (dex-if-nez single-line)
      (java-set-field "maxLines" 1)
      (when (dex-if-eq (java-field "maxLines") 1)
        (java-set-field "maxLines" (dex-sget "~Integer;" "MAX_VALUE" "I"))))
    (java-self "textChanged" this))
  (:method "setLines" "(I)V" (lines) (:public)
    (java-set-field "maxLines" (let ((%value-1 lines)) (java-set-field "minLines" %value-1) %value-1))
    (java-self "textChanged" this))
  (:method "setMaxLines" "(I)V" (max-lines) (:public)
    (java-set-field "maxLines" max-lines)
    (java-self "textChanged" this))
  (:get "getMaxLines" "maxLines")
  (:method "setMinLines" "(I)V" (min-lines) (:public)
    (java-set-field "minLines" min-lines)
    (java-self "textChanged" this))
  (:get "getMinLines" "minLines")
  (:method "setMaxWidth" "(I)V" (max-pixels) (:public)
    (java-set-field "maxWidth" max-pixels)
    (java-self "textChanged" this))
  (:get "getMaxWidth" "maxWidth")
  (:method "setMinWidth" "(I)V" (min-pixels) (:public)
    (java-set-field "minWidth" min-pixels)
    (java-set-field "minEms" 0)
    (java-self "textChanged" this))
  (:get "getMinWidth" "minWidth")
  (:method "setMinHeight" "(I)V" (min-pixels) (:public)
    (java-set-field "minHeight" min-pixels)
    (java-self "textChanged" this))
  (:get "getMinHeight" "minHeight")
  (:method "setMaxHeight" "(I)V" (max-pixels) (:public)
    (java-set-field "maxHeight" max-pixels)
    (java-self "textChanged" this))
  (:get "getMaxHeight" "maxHeight")
  (:method "setHeight" "(I)V" (pixels) (:public)
    (java-set-field "minHeight" (let ((%value-1 pixels)) (java-set-field "maxHeight" %value-1) %value-1))
    (java-self "textChanged" this))
  (:method "setWidth" "(I)V" (pixels) (:public)
    (java-set-field "minWidth" (let ((%value-1 pixels)) (java-set-field "maxWidth" %value-1) %value-1))
    (java-set-field "minEms" 0)
    (java-set-field "maxEms" -1)
    (java-self "textChanged" this))
  (:method "setMinEms" "(I)V" (min-ems) (:public)
    (java-set-field "minEms" min-ems)
    (java-set-field "minWidth" 0)
    (java-self "textChanged" this))
  (:get "getMinEms" "minEms")
  (:method "setMaxEms" "(I)V" (max-ems) (:public)
    (java-set-field "maxEms" max-ems)
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-self "textChanged" this))
  (:get "getMaxEms" "maxEms")
  (:method "setEms" "(I)V" (ems) (:public)
    (java-set-field "minEms" (let ((%value-1 ems)) (java-set-field "maxEms" %value-1) %value-1))
    (java-set-field "minWidth" 0)
    (java-set-field "maxWidth" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-self "textChanged" this))
  (:method "getLineCount" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "layout"))
                   (dex-invoke-virtual (java-field "layout") "~Layout;" "getLineCount" "()I")
                   0)))
  (:method "getLineBounds" "(I~Rect;)I" (line bounds) (:public)
    (when (dex-if-eqz (java-field "layout"))
      (progn
        (when (dex-if-nez bounds) (dex-invoke-virtual bounds "~Rect;" "set" "(IIII)V" 0 0 0 0))
        (java-return 0)))
    (let ((base (dex-invoke-virtual (java-field "layout") "~Layout;" "getLineBounds" "(I~Rect;)I" line bounds)))
      (let ((dx (java-self "getCompoundPaddingLeft" this)))
        (let ((dy (java-self "getTotalPaddingTop" this)))
          (when (dex-if-nez bounds) (dex-invoke-virtual bounds "~Rect;" "offset" "(II)V" dx dy))
          (java-return (dex-add-int base dy))))))
  (:delegate "getLetterSpacing" "()F" () "paint")
  (:method "setLetterSpacing" "(F)V" (letter-spacing) (:public)
    (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setLetterSpacing" "(F)V" letter-spacing)
    (java-self "textChanged" this))
  (:method "setImeHintLocales" "(~LocaleList;)V" (hint-locales) (:public))
  (:method "getImeHintLocales" "()~LocaleList;" () (:public) (java-return 0))
  (:set "setMarqueeRepeatLimit" "marqueeRepeatLimit" marquee-limit)
  (:get "getMarqueeRepeatLimit" "marqueeRepeatLimit")
  (:get "getTextCursorDrawable" "cursorDrawable")
  (:set "setTextCursorDrawable" "cursorDrawable" drawable)
  (:method "setTextCursorDrawable" "(I)V" (res) (:public)
    (java-set-field "cursorDrawable"
      (if (dex-if-nez res)
        (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;"
          "getDrawable" "(I)~Drawable;" res)
        0)))
  (:method "setEllipsize" "(~TextUtils$TruncateAt;)V" (where) (:public)
    (java-set-field "ellipsize" where)
    (java-self "textChanged" this))
  (:get "getEllipsize" "ellipsize")
  (:method "setLineSpacing" "(FF)V" (add mult) (:public)
    (java-set-field "spacingAdd" add)
    (java-set-field "spacingMult" mult)
    (java-self "textChanged" this))
  (:get "getLineSpacingExtra" "spacingAdd")
  (:get "getLineSpacingMultiplier" "spacingMult")
  (:method "setLineHeight" "(I)V" (line-height) (:public)
    (when (dex-if-ltz line-height)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "line height must not be negative"))))
    (let ((font-height (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getFontMetricsInt"
                         "(~Paint$FontMetricsInt;)I" 0)))
      (when (dex-if-ne line-height font-height)
        (java-self "setLineSpacing" this (dex-int-to-float (dex-sub-int line-height font-height))
          (dex-const-float #x3F800000)))))
  (:method "setLineHeight" "(IF)V" (unit line-height) (:public)
    (dex-invoke-virtual this :self "setLineHeight" "(I)V"
      (dex-invoke-static "~Math;" "round" "(F)I"
        (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F" unit line-height
          (dex-invoke-virtual (dex-invoke-virtual this :self "getResources" "()~Resources;") "~Resources;"
            "getDisplayMetrics" "()~DisplayMetrics;")))))
  (:method "getLineHeight" "()I" () (:public)
    (java-return (dex-invoke-static "~Math;" "round" "(F)I"
                   (dex-add-float
                     (dex-mul-float
                       (dex-int-to-float (dex-invoke-virtual (java-field "paint") "~TextPaint;"
                                           "getFontMetricsInt" "(~Paint$FontMetricsInt;)I" 0))
                       (java-field "spacingMult")) (java-field "spacingAdd")))))
  (:method "setIncludeFontPadding" "(Z)V" (includepad) (:public)
    (java-set-field "includePad" includepad)
    (java-self "textChanged" this))
  (:get "getIncludeFontPadding" "includePad")
  (:method "setBreakStrategy" "(I)V" (break-strategy) (:public)
    (java-set-field "breakStrategy" break-strategy)
    (java-self "textChanged" this))
  (:get "getBreakStrategy" "breakStrategy")
  (:method "setHyphenationFrequency" "(I)V" (hyphenation-frequency) (:public)
    (java-set-field "hyphenationFrequency" hyphenation-frequency)
    (java-self "textChanged" this))
  (:get "getHyphenationFrequency" "hyphenationFrequency")
  (:method "setJustificationMode" "(I)V" (justification-mode) (:public)
    (java-set-field "justificationMode" justification-mode)
    (java-self "textChanged" this))
  (:get "getJustificationMode" "justificationMode")
  (:method "setHorizontallyScrolling" "(Z)V" (whether) (:public)
    (java-set-field "horizontallyScrolling" whether)
    (java-self "textChanged" this))
  (:get "isHorizontallyScrollable" "horizontallyScrolling" (:public :final))
  (:method "setFirstBaselineToTopHeight" "(I)V" (first-baseline-to-top-height) (:public)
    (when (dex-if-ltz first-baseline-to-top-height)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "firstBaselineToTopHeight must be non-negative"))))
    (let ((fm (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getFontMetricsInt"
                "()~Paint$FontMetricsInt;")))
      (let ((top (if (dex-if-nez (java-field "includePad"))
                   (dex-iget fm "~Paint$FontMetricsInt;" "top" "I")
                   (dex-iget fm "~Paint$FontMetricsInt;" "ascent" "I"))))
        (when (dex-if-gt first-baseline-to-top-height (dex-invoke-static "~Math;" "abs" "(I)I" top))
          (dex-invoke-virtual this :self "setPadding" "(IIII)V"
            (dex-invoke-virtual this :self "getPaddingLeft" "()I")
            (dex-add-int first-baseline-to-top-height top)
            (dex-invoke-virtual this :self "getPaddingRight" "()I")
            (dex-invoke-virtual this :self "getPaddingBottom" "()I"))))))
  (:method "setLastBaselineToBottomHeight" "(I)V" (last-baseline-to-bottom-height) (:public)
    (when (dex-if-ltz last-baseline-to-bottom-height)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "lastBaselineToBottomHeight must be non-negative"))))
    (let ((fm (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getFontMetricsInt"
                "()~Paint$FontMetricsInt;")))
      (let ((bottom (if (dex-if-nez (java-field "includePad"))
                      (dex-iget fm "~Paint$FontMetricsInt;" "bottom" "I")
                      (dex-iget fm "~Paint$FontMetricsInt;" "descent" "I"))))
        (when (dex-if-gt last-baseline-to-bottom-height (dex-invoke-static "~Math;" "abs" "(I)I" bottom))
          (dex-invoke-virtual this :self "setPadding" "(IIII)V"
            (dex-invoke-virtual this :self "getPaddingLeft" "()I")
            (dex-invoke-virtual this :self "getPaddingTop" "()I")
            (dex-invoke-virtual this :self "getPaddingRight" "()I")
            (dex-sub-int last-baseline-to-bottom-height bottom))))))
  (:method "setAutoSizeTextTypeWithDefaults" "(I)V" (auto-size-text-type) (:public)
    (when (dex-if-eq auto-size-text-type (java-sget "AUTO_SIZE_TEXT_TYPE_NONE"))
      (progn (java-self "clearAutoSize" this) (java-return)))
    (when (dex-if-ne auto-size-text-type (java-sget "AUTO_SIZE_TEXT_TYPE_UNIFORM"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Unknown auto-size text type: " ("I" auto-size-text-type)))))
    (let ((dm (dex-invoke-virtual (dex-invoke-virtual this :self "getResources" "()~Resources;") "~Resources;"
                "getDisplayMetrics" "()~DisplayMetrics;")))
      (java-self "setUniform" this
        (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F"
          (dex-sget "~TypedValue;" "COMPLEX_UNIT_SP" "I") (dex-int-to-float 12) dm)
        (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F"
          (dex-sget "~TypedValue;" "COMPLEX_UNIT_SP" "I") (dex-int-to-float 112) dm) (dex-int-to-float 1))))
  (:method "setAutoSizeTextTypeUniformWithConfiguration" "(IIII)V"
      (auto-size-min-text-size auto-size-max-text-size auto-size-step-granularity unit) (:public)
    (let ((dm (dex-invoke-virtual (dex-invoke-virtual this :self "getResources" "()~Resources;") "~Resources;"
                "getDisplayMetrics" "()~DisplayMetrics;")))
      (let ((min (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F" unit
                   (dex-int-to-float auto-size-min-text-size) dm)))
        (let ((max (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F" unit
                     (dex-int-to-float auto-size-max-text-size) dm)))
          (let ((step (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F" unit
                        (dex-int-to-float auto-size-step-granularity) dm)))
            (when (dex-if-lez (dex-cmpg-float min (dex-int-to-float 0)))
              (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                           (java-string "Minimum auto-size text size (" ("F" min)
                             "px) is less or equal to (0px)"))))
            (when (dex-if-lez (dex-cmpg-float max min))
              (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                           (java-string "Maximum auto-size text size (" ("F" max)
                             "px) is less or equal to minimum auto-size text size (" ("F" min) "px)"))))
            (when (dex-if-lez (dex-cmpg-float step (dex-int-to-float 0)))
              (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                           (java-string "The auto-size step granularity (" ("F" step)
                             "px) is less or equal to (0px)"))))
            (java-self "setUniform" this min max step))))))
  (:method "setAutoSizeTextTypeUniformWithPresetSizes" "([II)V" (preset-sizes unit) (:public)
    (when (or (dex-if-eqz preset-sizes) (dex-if-eqz (dex-array-length preset-sizes)))
      (progn
        (java-self "setAutoSizeTextTypeWithDefaults" this (java-sget "AUTO_SIZE_TEXT_TYPE_UNIFORM"))
        (java-return)))
    (let ((px (dex-new-array "[I" (dex-array-length preset-sizes))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length px)) (setq i (dex-add-int i 1)))
          (let* ((%array-3 px) (%index-4 i))
            (dex-aput %array-3 %index-4
              (dex-invoke-static "~Math;" "round" "(F)I"
                (dex-invoke-static "~TypedValue;" "applyDimension" "(IF~DisplayMetrics;)F" unit
                  (dex-int-to-float (dex-aget preset-sizes i))
                  (dex-invoke-virtual (dex-invoke-virtual this :self "getResources" "()~Resources;")
                    "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;")))))))
      (dex-invoke-static "~Arrays;" "sort" "([I)V" px)
      (java-set-field "autoSizes"
        (dex-invoke-interface
          (dex-invoke-interface
            (dex-invoke-interface (dex-invoke-static "~Arrays;" "stream" "([I)~IntStream;" px) "~IntStream;"
              "filter" "(~IntPredicate;)~IntStream;"
              (dex-invoke-custom "~IntPredicate;" "test" "(I)Z"
                (:invoke-static :self "lambda$setAutoSizeTextTypeUniformWithPresetSizes$0" "(I)Z")))
            "~IntStream;" "distinct" "()~IntStream;") "~IntStream;" "toArray" "()[I"))
      (java-set-field "autoSizeGranularity" -1)
      (java-set-field "autoSizeType" (java-sget "AUTO_SIZE_TEXT_TYPE_UNIFORM"))
      (java-self "textChanged" this)))
  (:method "setUniform" "(FFF)V" (min max step) (:private)
    (let ((n (dex-add-int
               (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                                    (dex-float-to-double (dex-div-float (dex-sub-float max min) step)))) 1)))
      (java-set-field "autoSizes" (dex-new-array "[I" n))
      (let* ((i 0))
        (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
          (let* ((%array-3 (java-field "autoSizes")) (%index-4 i))
            (dex-aput %array-3 %index-4
              (dex-invoke-static "~Math;" "round" "(F)I"
                (dex-add-float min (dex-mul-float (dex-int-to-float i) step)))))))
      (java-set-field "autoSizes"
        (dex-invoke-interface
          (dex-invoke-interface
            (dex-invoke-static "~Arrays;" "stream" "([I)~IntStream;" (java-field "autoSizes")) "~IntStream;"
            "distinct" "()~IntStream;") "~IntStream;" "toArray" "()[I"))
      (java-set-field "autoSizeGranularity" (dex-invoke-static "~Math;" "round" "(F)I" step))
      (java-set-field "autoSizeType" (java-sget "AUTO_SIZE_TEXT_TYPE_UNIFORM"))
      (java-self "textChanged" this)))
  (:method "clearAutoSize" "()V" () (:private)
    (java-set-field "autoSizeType" (java-sget "AUTO_SIZE_TEXT_TYPE_NONE"))
    (java-set-field "autoSizes" (dex-new-array "[I" 0))
    (java-set-field "autoSizeGranularity" -1))
  (:get "getAutoSizeTextType" "autoSizeType")
  (:get "getAutoSizeStepGranularity" "autoSizeGranularity")
  (:method "getAutoSizeMinTextSize" "()I" () (:public)
    (java-return (if (dex-if-gtz (dex-array-length (java-field "autoSizes")))
                   (dex-aget (java-field "autoSizes") 0)
                   -1)))
  (:method "getAutoSizeMaxTextSize" "()I" () (:public)
    (java-return (if (dex-if-gtz (dex-array-length (java-field "autoSizes")))
                   (dex-aget (java-field "autoSizes")
                     (dex-sub-int (dex-array-length (java-field "autoSizes")) 1))
                   -1)))
  (:method "getAutoSizeTextAvailableSizes" "()[I" () (:public)
    (java-return (dex-check-cast "[I" (dex-invoke-virtual (java-field "autoSizes") "[I" "clone" "()~Object;"))))
  (:method "setCompoundDrawables" "(~Drawable;~Drawable;~Drawable;~Drawable;)V" (left top right bottom)
      (:public)
    (let ((d (java-array "[~Drawable;" left top right bottom)))
      (let* ((i 0))
        (java-loop ((dex-if-lt i 4) (setq i (dex-add-int i 1)))
          (when (and
                  (dex-if-nez (dex-aget-object (java-field "compound") i))
                  (dex-if-ne (dex-aget-object (java-field "compound") i) (dex-aget-object d i)))
            (dex-invoke-virtual (dex-aget-object (java-field "compound") i) "~Drawable;" "setCallback"
              "(~Drawable$Callback;)V" 0))
          (let* ((%array-3 (java-field "compound")) (%index-4 i))
            (dex-aput-object %array-3 %index-4 (dex-aget-object d i)))
          (when (dex-if-nez (dex-aget-object d i))
            (progn
              (dex-invoke-virtual (dex-aget-object d i) "~Drawable;" "setCallback" "(~Drawable$Callback;)V"
                this)
              (when (dex-if-nez (java-field "compoundTint"))
                (dex-invoke-virtual (dex-aget-object d i) "~Drawable;" "setTintList" "(~ColorStateList;)V"
                  (java-field "compoundTint")))
              (when (dex-if-nez (java-field "compoundTintMode"))
                (dex-invoke-virtual (dex-aget-object d i) "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V"
                  (java-field "compoundTintMode")))
              (when (dex-if-nez (dex-invoke-virtual (dex-aget-object d i) "~Drawable;" "isStateful" "()Z"))
                (dex-invoke-virtual (dex-aget-object d i) "~Drawable;" "setState" "([I)Z"
                  (dex-invoke-virtual this :self "getDrawableState" "()[I")))))))
      (java-self "textChanged" this)))
  (:method "setCompoundDrawablesWithIntrinsicBounds" "(~Drawable;~Drawable;~Drawable;~Drawable;)V"
      (left top right bottom) (:public)
    (java-for-each (d "[~Drawable;" (java-array "[~Drawable;" left top right bottom))
      (when (dex-if-nez d)
        (dex-invoke-virtual d "~Drawable;" "setBounds" "(IIII)V" 0 0
          (dex-invoke-virtual d "~Drawable;" "getIntrinsicWidth" "()I")
          (dex-invoke-virtual d "~Drawable;" "getIntrinsicHeight" "()I"))))
    (java-self "setCompoundDrawables" this left top right bottom))
  (:method "setCompoundDrawablesWithIntrinsicBounds" "(IIII)V" (left top right bottom) (:public)
    (dex-invoke-virtual this :self "setCompoundDrawablesWithIntrinsicBounds"
      "(~Drawable;~Drawable;~Drawable;~Drawable;)V" (java-self "load" this left) (java-self "load" this top)
      (java-self "load" this right) (java-self "load" this bottom)))
  (:method "load" "(I)~Drawable;" (id) (:private)
    (java-return (if (dex-if-nez id)
                   (dex-invoke-virtual (dex-invoke-virtual this :self "getContext" "()~Context;") "~Context;"
                     "getDrawable" "(I)~Drawable;" id)
                   0)))
  (:method "setCompoundDrawablesRelative" "(~Drawable;~Drawable;~Drawable;~Drawable;)V" (start top end bottom)
      (:public)
    (java-self "setCompoundDrawables" this start top end bottom))
  (:method "setCompoundDrawablesRelativeWithIntrinsicBounds" "(~Drawable;~Drawable;~Drawable;~Drawable;)V"
      (start top end bottom) (:public)
    (dex-invoke-virtual this :self "setCompoundDrawablesWithIntrinsicBounds"
      "(~Drawable;~Drawable;~Drawable;~Drawable;)V" start top end bottom))
  (:method "setCompoundDrawablesRelativeWithIntrinsicBounds" "(IIII)V" (start top end bottom) (:public)
    (dex-invoke-virtual this :self "setCompoundDrawablesWithIntrinsicBounds" "(IIII)V" start top end bottom))
  (:method "getCompoundDrawables" "()[~Drawable;" () (:public)
    (java-return (dex-check-cast "[~Drawable;"
                   (dex-invoke-virtual (java-field "compound") "[~Drawable;" "clone" "()~Object;"))))
  (:method "getCompoundDrawablesRelative" "()[~Drawable;" () (:public)
    (java-return (dex-check-cast "[~Drawable;"
                   (dex-invoke-virtual (java-field "compound") "[~Drawable;" "clone" "()~Object;"))))
  (:method "setCompoundDrawablePadding" "(I)V" (pad) (:public)
    (java-set-field "drawablePadding" pad)
    (java-self "textChanged" this))
  (:get "getCompoundDrawablePadding" "drawablePadding")
  (:method "setCompoundDrawableTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "compoundTint" tint)
    (java-for-each (d "[~Drawable;" (java-field "compound"))
      (when (dex-if-nez d) (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V" tint))))
  (:get "getCompoundDrawableTintList" "compoundTint")
  (:method "setCompoundDrawableTintMode" "(~PorterDuff$Mode;)V" (tint-mode) (:public)
    (java-set-field "compoundTintMode" tint-mode)
    (java-for-each (d "[~Drawable;" (java-field "compound"))
      (when (dex-if-nez d) (dex-invoke-virtual d "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" tint-mode))))
  (:get "getCompoundDrawableTintMode" "compoundTintMode")
  (:method "verifyDrawable" "(~Drawable;)Z" (who) (:protected)
    (java-for-each (d "[~Drawable;" (java-field "compound")) (when (dex-if-eq d who) (java-return 1)))
    (java-return (dex-invoke-super this "~View;" "verifyDrawable" "(~Drawable;)Z" who)))
  (:method "side" "(IZ)I" (i horizontal) (:private)
    (let ((d (dex-aget-object (java-field "compound") i)))
      (when (dex-if-eqz d) (java-return 0))
      (java-return (dex-add-int
                     (if (dex-if-nez horizontal)
                       (dex-invoke-virtual (dex-invoke-virtual d "~Drawable;" "getBounds" "()~Rect;") "~Rect;"
                         "width" "()I")
                       (dex-invoke-virtual (dex-invoke-virtual d "~Drawable;" "getBounds" "()~Rect;") "~Rect;"
                         "height" "()I")) (java-field "drawablePadding")))))
  (:method "getCompoundPaddingLeft" "()I" () (:public)
    (java-return (dex-add-int (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                   (java-self "side" this 0 1))))
  (:method "getCompoundPaddingTop" "()I" () (:public)
    (java-return (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                   (java-self "side" this 1 0))))
  (:method "getCompoundPaddingRight" "()I" () (:public)
    (java-return (dex-add-int (dex-invoke-virtual this :self "getPaddingRight" "()I")
                   (java-self "side" this 2 1))))
  (:method "getCompoundPaddingBottom" "()I" () (:public)
    (java-return (dex-add-int (dex-invoke-virtual this :self "getPaddingBottom" "()I")
                   (java-self "side" this 3 0))))
  (:method "getCompoundPaddingStart" "()I" () (:public)
    (java-return (java-self "getCompoundPaddingLeft" this)))
  (:method "getCompoundPaddingEnd" "()I" () (:public)
    (java-return (java-self "getCompoundPaddingRight" this)))
  (:method "getTotalPaddingLeft" "()I" () (:public) (java-return (java-self "getCompoundPaddingLeft" this)))
  (:method "getTotalPaddingRight" "()I" () (:public) (java-return (java-self "getCompoundPaddingRight" this)))
  (:method "getTotalPaddingStart" "()I" () (:public) (java-return (java-self "getTotalPaddingLeft" this)))
  (:method "getTotalPaddingEnd" "()I" () (:public) (java-return (java-self "getTotalPaddingRight" this)))
  (:method "getTotalPaddingTop" "()I" () (:public)
    (java-return (dex-add-int (java-self "getCompoundPaddingTop" this) (java-self "verticalOffset" this))))
  (:method "getTotalPaddingBottom" "()I" () (:public)
    (let ((inner (dex-sub-int
                   (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
                     (java-self "getCompoundPaddingTop" this)) (java-self "getCompoundPaddingBottom" this))))
      (java-return (dex-add-int (java-self "getCompoundPaddingBottom" this)
                     (if (dex-if-eqz (java-field "layout"))
                       0
                       (dex-sub-int
                         (dex-invoke-static "~Math;" "max" "(II)I" 0
                           (dex-sub-int inner (dex-invoke-virtual (java-field "layout") "~Layout;" "getHeight"
                                                "()I"))) (java-self "verticalOffset" this)))))))
  (:method "verticalOffset" "()I" () (:private)
    (when (dex-if-eqz (java-field "layout")) (java-return 0))
    (let ((space (dex-sub-int
                   (dex-sub-int
                     (dex-sub-int (dex-invoke-virtual this :self "getHeight" "()I")
                       (java-self "getCompoundPaddingTop" this)) (java-self "getCompoundPaddingBottom" this))
                   (java-self "shownHeight" this))))
      (when (dex-if-lez space) (java-return 0))
      (let ((g (dex-and-int (java-field "gravity") (dex-sget "~Gravity;" "VERTICAL_GRAVITY_MASK" "I"))))
        (java-return (if (dex-if-eq g (dex-sget "~Gravity;" "BOTTOM" "I"))
                       space
                       (if (dex-if-eq g (dex-sget "~Gravity;" "CENTER_VERTICAL" "I")) (dex-div-int space 2) 0))))))
  (:method "shownText" "()~CharSequence;" () (:private)
    (let ((t% (if (and
                    (dex-if-eqz (dex-invoke-interface (java-field "text") "~CharSequence;" "length" "()I"))
                    (dex-if-nez (java-field "hint")))
                (java-field "hint")
                (java-field "text"))))
      (when (dex-if-nez (java-field "transformation"))
        (setq t% (dex-invoke-interface (java-field "transformation") "~TransformationMethod;"
                   "getTransformation" "(~CharSequence;~View;)~CharSequence;" t% this)))
      (when (dex-if-nez (java-field "allCaps"))
        (setq t% (dex-invoke-virtual (dex-invoke-interface t% "~CharSequence;" "toString" "()~String;")
                   "~String;" "toUpperCase" "(~Locale;)~String;" (java-self "getTextLocale" this))))
      (when (and
              (and (dex-if-nez (java-field "singleLine")) (dex-if-eqz (java-field "transformation")))
              (dex-if-gez (dex-invoke-static "~TextUtils;" "indexOf" "(~CharSequence;C)I" t% 10)))
        (setq t% (dex-invoke-virtual (dex-invoke-interface t% "~CharSequence;" "toString" "()~String;")
                   "~String;" "replace" "(CC)~String;" 10 32)))
      (java-return t%)))
  (:method "makeLayout" "(~CharSequence;I)~Layout;" (t% width) (:private)
    (let ((rtl (b2i (dex-if-eq (dex-invoke-virtual this :self "getLayoutDirection" "()I")
                      (dex-sget "~View;" "LAYOUT_DIRECTION_RTL" "I")))))
      (let ((align (block switch-1
                     (let ((%switch-2 (dex-invoke-virtual this :self "getTextAlignment" "()I")))
                       (tagbody
                         (dex-sparse-switch %switch-2 ((2) case-3) ((3) case-4) ((4) case-5) ((5) case-6)
                           ((6) case-7) (:default case-8))
                         case-3
                         (return-from switch-1 (dex-sget-object "~Layout$Alignment;" "ALIGN_NORMAL"
                                                 "~Layout$Alignment;"))
                         case-4
                         (return-from switch-1 (dex-sget-object "~Layout$Alignment;" "ALIGN_OPPOSITE"
                                                 "~Layout$Alignment;"))
                         case-5
                         (return-from switch-1 (dex-sget-object "~Layout$Alignment;" "ALIGN_CENTER"
                                                 "~Layout$Alignment;"))
                         case-6
                         (return-from switch-1 (if (dex-if-nez rtl)
                                                 (dex-sget-object "~Layout$Alignment;" "ALIGN_OPPOSITE"
                                                   "~Layout$Alignment;")
                                                 (dex-sget-object "~Layout$Alignment;" "ALIGN_NORMAL"
                                                   "~Layout$Alignment;")))
                         case-7
                         (return-from switch-1 (if (dex-if-nez rtl)
                                                 (dex-sget-object "~Layout$Alignment;" "ALIGN_NORMAL"
                                                   "~Layout$Alignment;")
                                                 (dex-sget-object "~Layout$Alignment;" "ALIGN_OPPOSITE"
                                                   "~Layout$Alignment;")))
                         case-8
                         (return-from switch-1 (block switch-9
                                                 (let ((%switch-10 (dex-and-int
                                                                     (dex-invoke-static "~Gravity;"
                                                                       "getAbsoluteGravity" "(II)I"
                                                                       (java-field "gravity") (dex-invoke-virtual
                                                                                                this
                                                                                                :self
                                                                                                "getLayoutDirection"
                                                                                                "()I"))
                                                                     (dex-sget "~Gravity;"
                                                                       "HORIZONTAL_GRAVITY_MASK" "I"))))
                                                   (tagbody
                                                     (dex-sparse-switch %switch-10 ((1) case-11) ((5) case-12)
                                                       (:default case-13))
                                                     case-11
                                                     (return-from switch-9 (dex-sget-object
                                                                             "~Layout$Alignment;"
                                                                             "ALIGN_CENTER"
                                                                             "~Layout$Alignment;"))
                                                     case-12
                                                     (return-from switch-9 (dex-sget-object
                                                                             "~Layout$Alignment;"
                                                                             "ALIGN_OPPOSITE"
                                                                             "~Layout$Alignment;"))
                                                     case-13
                                                     (return-from switch-9 (dex-sget-object
                                                                             "~Layout$Alignment;"
                                                                             "ALIGN_NORMAL"
                                                                             "~Layout$Alignment;")))))))))))
        (let ((b (dex-invoke-virtual
                   (dex-invoke-virtual
                     (dex-invoke-virtual
                       (dex-invoke-virtual
                         (dex-invoke-virtual
                           (dex-invoke-virtual
                             (dex-invoke-static "~StaticLayout$Builder;" "obtain"
                               "(~CharSequence;II~TextPaint;I)~StaticLayout$Builder;" t% 0
                               (dex-invoke-interface t% "~CharSequence;" "length" "()I") (java-field "paint")
                               (dex-invoke-static "~Math;" "max" "(II)I" 0 width)) "~StaticLayout$Builder;"
                             "setAlignment" "(~Layout$Alignment;)~StaticLayout$Builder;" align)
                           "~StaticLayout$Builder;" "setLineSpacing" "(FF)~StaticLayout$Builder;"
                           (java-field "spacingAdd") (java-field "spacingMult")) "~StaticLayout$Builder;"
                         "setIncludePad" "(Z)~StaticLayout$Builder;" (java-field "includePad"))
                       "~StaticLayout$Builder;" "setBreakStrategy" "(I)~StaticLayout$Builder;"
                       (java-field "breakStrategy")) "~StaticLayout$Builder;" "setHyphenationFrequency"
                     "(I)~StaticLayout$Builder;" (java-field "hyphenationFrequency")) "~StaticLayout$Builder;"
                   "setJustificationMode" "(I)~StaticLayout$Builder;" (java-field "justificationMode"))))
          (when (dex-if-ne (java-field "maxLines") (dex-sget "~Integer;" "MAX_VALUE" "I"))
            (dex-invoke-virtual b "~StaticLayout$Builder;" "setMaxLines" "(I)~StaticLayout$Builder;"
              (java-field "maxLines")))
          (when (dex-if-nez (java-field "ellipsize"))
            (dex-invoke-virtual
              (dex-invoke-virtual b "~StaticLayout$Builder;" "setEllipsize"
                "(~TextUtils$TruncateAt;)~StaticLayout$Builder;" (java-field "ellipsize"))
              "~StaticLayout$Builder;" "setEllipsizedWidth" "(I)~StaticLayout$Builder;" width))
          (java-return (dex-invoke-virtual b "~StaticLayout$Builder;" "build" "()Landroid/text/StaticLayout;"))))))
  (:method "shownHeight" "()I" () (:private)
    (let ((lines (dex-invoke-virtual (java-field "layout") "~Layout;" "getLineCount" "()I")))
      (let ((h (if (dex-if-gt lines (java-field "maxLines"))
                 (dex-invoke-virtual (java-field "layout") "~Layout;" "getLineTop" "(I)I"
                   (java-field "maxLines"))
                 (dex-invoke-virtual (java-field "layout") "~Layout;" "getHeight" "()I"))))
        (when (dex-if-lt lines (java-field "minLines"))
          (setq h (dex-add-int h (dex-mul-int (dex-sub-int (java-field "minLines") lines)
                                   (java-self "getLineHeight" this)))))
        (java-return h))))
  (:method "textWidth" "(~Layout;)I" (l) (:private :static)
    (let ((w (dex-int-to-float 0)))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual l "~Layout;" "getLineCount" "()I"))
                    (setq i (dex-add-int i 1)))
          (setq w (dex-invoke-static "~Math;" "max" "(FF)F" w
                    (dex-invoke-virtual l "~Layout;" "getLineWidth" "(I)F" i)))))
      (java-return (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D" (dex-float-to-double w))))))
  (:method "onMeasure" "(II)V" (width-measure-spec height-measure-spec) (:protected)
    (let ((wmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" width-measure-spec)))
      (let ((wsize (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" width-measure-spec)))
        (let ((hmode (dex-invoke-static "~View$MeasureSpec;" "getMode" "(I)I" height-measure-spec)))
          (let ((hsize (dex-invoke-static "~View$MeasureSpec;" "getSize" "(I)I" height-measure-spec)))
            (let ((pad-h (dex-add-int (java-self "getCompoundPaddingLeft" this)
                           (java-self "getCompoundPaddingRight" this))))
              (let ((pad-v (dex-add-int (java-self "getCompoundPaddingTop" this)
                             (java-self "getCompoundPaddingBottom" this))))
                (let ((avail (if (or
                                   (dex-if-eq wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                                   (dex-if-nez (java-field "horizontallyScrolling")))
                               (dex-div-int (dex-sget "~Integer;" "MAX_VALUE" "I") 4)
                               (dex-invoke-static "~Math;" "max" "(II)I" 0 (dex-sub-int wsize pad-h)))))
                  (setq avail (dex-invoke-static "~Math;" "min" "(II)I" avail
                                (if (dex-if-eq (java-field "maxWidth") (dex-sget "~Integer;" "MAX_VALUE" "I"))
                                  avail
                                  (dex-invoke-static "~Math;" "max" "(II)I" 0
                                    (dex-sub-int (java-field "maxWidth") pad-h)))))
                  (when (dex-if-gtz (java-field "maxEms"))
                    (setq avail (dex-invoke-static "~Math;" "min" "(II)I" avail
                                  (dex-mul-int (java-field "maxEms") (java-self "getLineHeight" this)))))
                  (let ((t% (java-self "shownText" this)))
                    (when (and
                            (and
                              (and
                                (dex-if-eq (java-field "autoSizeType")
                                  (java-sget "AUTO_SIZE_TEXT_TYPE_UNIFORM"))
                                (dex-if-ne wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")))
                              (dex-if-ne hmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I")))
                            (dex-if-gtz (dex-array-length (java-field "autoSizes"))))
                      (let ((avail-h (dex-invoke-static "~Math;" "max" "(II)I" 0 (dex-sub-int hsize pad-v))))
                        (let* ((i (dex-sub-int (dex-array-length (java-field "autoSizes")) 1)))
                          (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
                            (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setTextSize" "(F)V"
                              (dex-int-to-float (dex-aget (java-field "autoSizes") i)))
                            (let ((l (java-self "makeLayout" this t% avail)))
                              (when (or
                                      (dex-if-eqz i)
                                      (and
                                        (and
                                          (dex-if-le (dex-invoke-virtual l "~Layout;" "getHeight" "()I")
                                            avail-h)
                                          (dex-if-le (dex-invoke-virtual l "~Layout;" "getLineCount" "()I")
                                            (java-field "maxLines")))
                                        (dex-if-le (java-static "textWidth" l) avail)))
                                (return-from break)))))))
                    (java-set-field "layout" (java-self "makeLayout" this t% avail))
                    (let ((w (dex-add-int (java-static "textWidth" (java-field "layout")) pad-h)))
                      (let ((h (dex-add-int (java-self "shownHeight" this) pad-v)))
                        (when (dex-if-nez (dex-aget-object (java-field "compound") 0))
                          (setq h (dex-invoke-static "~Math;" "max" "(II)I" h
                                    (dex-add-int
                                      (dex-add-int
                                        (dex-invoke-virtual
                                          (dex-invoke-virtual (dex-aget-object (java-field "compound") 0)
                                            "~Drawable;" "getBounds" "()~Rect;") "~Rect;" "height" "()I")
                                        (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                                      (dex-invoke-virtual this :self "getPaddingBottom" "()I")))))
                        (when (dex-if-nez (dex-aget-object (java-field "compound") 2))
                          (setq h (dex-invoke-static "~Math;" "max" "(II)I" h
                                    (dex-add-int
                                      (dex-add-int
                                        (dex-invoke-virtual
                                          (dex-invoke-virtual (dex-aget-object (java-field "compound") 2)
                                            "~Drawable;" "getBounds" "()~Rect;") "~Rect;" "height" "()I")
                                        (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                                      (dex-invoke-virtual this :self "getPaddingBottom" "()I")))))
                        (setq w (dex-invoke-static "~Math;" "max" "(II)I" w
                                  (dex-invoke-static "~Math;" "max" "(II)I"
                                    (dex-invoke-virtual this :self "getSuggestedMinimumWidth" "()I")
                                    (if (dex-if-gtz (java-field "minEms"))
                                      (dex-add-int
                                        (dex-mul-int (java-field "minEms") (java-self "getLineHeight" this))
                                        pad-h)
                                      (java-field "minWidth")))))
                        (setq h (dex-invoke-static "~Math;" "max" "(II)I"
                                  (dex-invoke-static "~Math;" "min" "(II)I" h (java-field "maxHeight"))
                                  (dex-invoke-static "~Math;" "max" "(II)I"
                                    (dex-invoke-virtual this :self "getSuggestedMinimumHeight" "()I")
                                    (java-field "minHeight"))))
                        (when (and
                                (dex-if-ne wmode (dex-sget "~View$MeasureSpec;" "UNSPECIFIED" "I"))
                                (dex-if-gt w wsize))
                          (setq w wsize))
                        (dex-invoke-virtual this :self "setMeasuredDimension" "(II)V"
                          (dex-invoke-static "~View;" "resolveSize" "(II)I" w width-measure-spec)
                          (dex-invoke-static "~View;" "resolveSize" "(II)I" h height-measure-spec))
                        (let ((inner (dex-invoke-static "~Math;" "max" "(II)I" 0
                                       (dex-sub-int (dex-invoke-virtual this :self "getMeasuredWidth" "()I")
                                         pad-h))))
                          (when (and
                                  (dex-if-ne inner avail)
                                  (not (dex-if-nez (java-field "horizontallyScrolling"))))
                            (java-set-field "layout" (java-self "makeLayout" this t% inner)))))))))))))))
  (:method "getOffsetForPosition" "(FF)I" (x y) (:public)
    (when (dex-if-eqz (java-field "layout")) (java-return -1))
    (let ((line (dex-invoke-virtual (java-field "layout") "~Layout;" "getLineForVertical" "(I)I"
                  (dex-float-to-int (dex-add-float
                                      (dex-sub-float y (dex-int-to-float (java-self "getTotalPaddingTop" this)))
                                      (dex-int-to-float (dex-invoke-virtual this :self "getScrollY" "()I")))))))
      (java-return (dex-invoke-virtual (java-field "layout") "~Layout;" "getOffsetForHorizontal" "(IF)I" line
                     (dex-add-float
                       (dex-sub-float x (dex-int-to-float (java-self "getTotalPaddingLeft" this)))
                       (dex-int-to-float (dex-invoke-virtual this :self "getScrollX" "()I")))))))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected)
    (let ((w (dex-invoke-virtual this :self "getWidth" "()I")))
      (let ((h (dex-invoke-virtual this :self "getHeight" "()I")))
        (let ((top (java-self "getCompoundPaddingTop" this)))
          (let ((bottom (dex-sub-int h (java-self "getCompoundPaddingBottom" this))))
            (let ((left (java-self "getCompoundPaddingLeft" this)))
              (let ((right (dex-sub-int w (java-self "getCompoundPaddingRight" this))))
                (java-self "drawCompound" this canvas 0 (dex-invoke-virtual this :self "getPaddingLeft" "()I")
                  (dex-add-int top (dex-div-int
                                     (dex-sub-int (dex-sub-int bottom top) (java-self "height" this 0)) 2)))
                (java-self "drawCompound" this canvas 2
                  (dex-sub-int (dex-sub-int w (dex-invoke-virtual this :self "getPaddingRight" "()I"))
                    (java-self "width" this 2))
                  (dex-add-int top (dex-div-int
                                     (dex-sub-int (dex-sub-int bottom top) (java-self "height" this 2)) 2)))
                (java-self "drawCompound" this canvas 1
                  (dex-add-int left (dex-div-int
                                      (dex-sub-int (dex-sub-int right left) (java-self "width" this 1)) 2))
                  (dex-invoke-virtual this :self "getPaddingTop" "()I"))
                (java-self "drawCompound" this canvas 3
                  (dex-add-int left (dex-div-int
                                      (dex-sub-int (dex-sub-int right left) (java-self "width" this 3)) 2))
                  (dex-sub-int (dex-sub-int h (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                    (java-self "height" this 3)))
                (when (dex-if-eqz (java-field "layout")) (java-return))
                (let ((show-hint (b2i (and
                                        (and
                                          (dex-if-eqz (dex-invoke-interface (java-field "text")
                                                        "~CharSequence;" "length" "()I"))
                                          (dex-if-nez (java-field "hint")))
                                        (dex-if-nez (java-field "hintColors"))))))
                  (let ((color (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getColor" "()I")))
                    (when (dex-if-nez show-hint)
                      (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setColor" "(I)V"
                        (dex-invoke-virtual (java-field "hintColors") "~ColorStateList;" "getColorForState"
                          "([II)I" (dex-invoke-virtual this :self "getDrawableState" "()[I")
                          (dex-invoke-virtual (java-field "hintColors") "~ColorStateList;" "getDefaultColor"
                            "()I"))))
                    (dex-invoke-virtual canvas "~Canvas;" "save" "()I")
                    (dex-invoke-virtual canvas "~Canvas;" "clipRect" "(IIII)Z"
                      (dex-add-int left (dex-invoke-virtual this :self "getScrollX" "()I"))
                      (dex-add-int (dex-invoke-virtual this :self "getPaddingTop" "()I")
                        (dex-invoke-virtual this :self "getScrollY" "()I"))
                      (dex-add-int right (dex-invoke-virtual this :self "getScrollX" "()I"))
                      (dex-add-int (dex-sub-int h (dex-invoke-virtual this :self "getPaddingBottom" "()I"))
                        (dex-invoke-virtual this :self "getScrollY" "()I")))
                    (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V" (dex-int-to-float left)
                      (dex-int-to-float (dex-add-int top (java-self "verticalOffset" this))))
                    (dex-invoke-virtual (java-field "layout") "~Layout;" "draw" "(~Canvas;)V" canvas)
                    (dex-invoke-virtual canvas "~Canvas;" "restore" "()V")
                    (dex-invoke-virtual (java-field "paint") "~TextPaint;" "setColor" "(I)V" color))))))))))
  (:method "width" "(I)I" (i) (:private)
    (java-return (if (dex-if-nez (dex-aget-object (java-field "compound") i))
                   (dex-invoke-virtual
                     (dex-invoke-virtual (dex-aget-object (java-field "compound") i) "~Drawable;" "getBounds"
                       "()~Rect;") "~Rect;" "width" "()I")
                   0)))
  (:method "height" "(I)I" (i) (:private)
    (java-return (if (dex-if-nez (dex-aget-object (java-field "compound") i))
                   (dex-invoke-virtual
                     (dex-invoke-virtual (dex-aget-object (java-field "compound") i) "~Drawable;" "getBounds"
                       "()~Rect;") "~Rect;" "height" "()I")
                   0)))
  (:method "drawCompound" "(~Canvas;III)V" (canvas i x y) (:private)
    (let ((d (dex-aget-object (java-field "compound") i)))
      (when (dex-if-eqz d) (java-return))
      (dex-invoke-virtual canvas "~Canvas;" "save" "()I")
      (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
        (dex-int-to-float (dex-sub-int x (dex-iget (dex-invoke-virtual d "~Drawable;" "getBounds" "()~Rect;")
                                           "~Rect;" "left" "I")))
        (dex-int-to-float (dex-sub-int y (dex-iget (dex-invoke-virtual d "~Drawable;" "getBounds" "()~Rect;")
                                           "~Rect;" "top" "I"))))
      (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas)
      (dex-invoke-virtual canvas "~Canvas;" "restore" "()V")))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "NO_FILTERS" (dex-new-array "[~InputFilter;" 0))
    (java-sput "APPEARANCE_ATTRS" (java-array "[I" 16842901 16842903 16842904 16843660))
    (java-sput "TEXT_ATTRS" (java-array "[I" 16842804 16843087 16843088 16842901 16842904)))
  (:method "lambda$setAutoSizeTextTypeUniformWithPresetSizes$0" "(I)Z" (v) (:private :static :synthetic)
    (java-return (b2i (dex-if-gtz v)))))
(java-class "~TextView$BufferType;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~TextView;")
  (:enums "NORMAL" "SPANNABLE" "EDITABLE")
  (:field "$VALUES" "[~TextView$BufferType;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NORMAL" :self (java-new :self "(~String;I)V" (dex-const-string "NORMAL") 0))
    (dex-sput-object :self "SPANNABLE" :self (java-new :self "(~String;I)V" (dex-const-string "SPANNABLE") 1))
    (dex-sput-object :self "EDITABLE" :self (java-new :self "(~String;I)V" (dex-const-string "EDITABLE") 2))
    (let ((%values (dex-new-array "[~TextView$BufferType;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "NORMAL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "SPANNABLE" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "EDITABLE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~TextView$OnEditorActionListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~TextView;")
  (:method "onEditorAction" "(~TextView;I~KeyEvent;)Z" (v action-id event) (:public :abstract)))
(java-class "~TextView$ChangeWatcher;"
  (:super "~Object;" :interfaces ("~TextWatcher;" "Landroid/text/NoCopySpan;") :access (:private :final)
    :source t :outer "~TextView;")
  (:field "this$0" "~TextView;" (:final :synthetic))
  (:method "<init>" "(~TextView;)V" (%outer) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "beforeTextChanged" "(~CharSequence;III)V" (s start count after) (:public)
    (when (dex-if-eq s (dex-iget-object (java-field "this$0") "~TextView;" "text" "~CharSequence;"))
      (dex-invoke-direct (java-field "this$0") "~TextView;" "sendBeforeTextChanged" "(~CharSequence;III)V" s
        start count after)))
  (:method "onTextChanged" "(~CharSequence;III)V" (s start before count) (:public)
    (when (dex-if-eq s (dex-iget-object (java-field "this$0") "~TextView;" "text" "~CharSequence;"))
      (progn
        (dex-invoke-direct (java-field "this$0") "~TextView;" "textChanged" "()V")
        (dex-invoke-direct (java-field "this$0") "~TextView;" "sendOnTextChanged" "(~CharSequence;III)V" s
          start before count))))
  (:method "afterTextChanged" "(~Editable;)V" (s) (:public)
    (when (dex-if-eq s (dex-iget-object (java-field "this$0") "~TextView;" "text" "~CharSequence;"))
      (dex-invoke-direct (java-field "this$0") "~TextView;" "sendAfterTextChanged" "(~Editable;)V" s))))
(java-class "~ThemedSpinnerAdapter;"
  (:super "~Object;" :interfaces ("~SpinnerAdapter;") :access (:public :abstract :interface) :source t)
  (:method "setDropDownViewTheme" "(~Resources$Theme;)V" (theme) (:public :abstract))
  (:method "getDropDownViewTheme" "()~Resources$Theme;" () (:public :abstract)))
(java-class "~TimePicker;"
  (:super "~FrameLayout;" :access (:public) :source t)
  (:fields "I" (:private) "hour" "minute")
  (:field "is24Hour" "Z" (:private))
  (:field "listener" "~TimePicker$OnTimeChangedListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "is24Hour"
      (dex-invoke-static "~DateFormat;" "is24HourFormat" "(~Context;)Z"
        (dex-invoke-virtual this :self "getContext" "()~Context;")))
    (let ((c (dex-invoke-static "~Calendar;" "getInstance" "()~Calendar;")))
      (java-set-field "hour" (dex-invoke-virtual c "~Calendar;" "get" "(I)I"
                               (dex-sget "~Calendar;" "HOUR_OF_DAY" "I")))
      (java-set-field "minute" (dex-invoke-virtual c "~Calendar;" "get" "(I)I"
                                 (dex-sget "~Calendar;" "MINUTE" "I")))))
  (:method "setHour" "(I)V" (hour) (:public)
    (when (and (and (dex-if-gez hour) (dex-if-le hour 23)) (dex-if-ne hour (java-field "hour")))
      (progn (java-set-field "hour" hour) (java-self "changed" this))))
  (:get "getHour" "hour")
  (:method "setMinute" "(I)V" (minute) (:public)
    (when (and (and (dex-if-gez minute) (dex-if-le minute 59)) (dex-if-ne minute (java-field "minute")))
      (progn (java-set-field "minute" minute) (java-self "changed" this))))
  (:get "getMinute" "minute")
  (:method "setCurrentHour" "(~Integer;)V" (current-hour) (:public)
    (java-self "setHour" this (dex-invoke-virtual current-hour "~Integer;" "intValue" "()I")))
  (:method "getCurrentHour" "()~Integer;" () (:public)
    (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "hour"))))
  (:method "setCurrentMinute" "(~Integer;)V" (current-minute) (:public)
    (java-self "setMinute" this (dex-invoke-virtual current-minute "~Integer;" "intValue" "()I")))
  (:method "getCurrentMinute" "()~Integer;" () (:public)
    (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "minute"))))
  (:method "setIs24HourView" "(~Boolean;)V" (is24-hour-view) (:public)
    (when (dex-if-nez is24-hour-view)
      (java-set-field "is24Hour" (dex-invoke-virtual is24-hour-view "~Boolean;" "booleanValue" "()Z"))))
  (:get "is24HourView" "is24Hour")
  (:set "setOnTimeChangedListener" "listener" on-time-changed-listener)
  (:method "changed" "()V" () (:private)
    (when (dex-if-nez (java-field "listener"))
      (dex-invoke-interface (java-field "listener") "~TimePicker$OnTimeChangedListener;" "onTimeChanged"
        "(~TimePicker;II)V" this (java-field "hour") (java-field "minute"))))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~TimePicker$OnTimeChangedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~TimePicker;")
  (:method "onTimeChanged" "(~TimePicker;II)V" (view hour-of-day minute) (:public :abstract)))
(java-class "~Toast;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("LENGTH_SHORT" 0) ("LENGTH_LONG" 1))
  (:field "text" "~CharSequence;" (:private))
  (:field "duration" "I" (:private))
  (:field "view" "~View;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "makeText" "(~Context;~CharSequence;I)~Toast;" (context text duration) (:public :static)
    (let ((t% (java-new :self "(~Context;)V" context)))
      (dex-iput-object t% :self "text" "~CharSequence;" text)
      (dex-iput t% :self "duration" "I" duration)
      (java-return t%)))
  (:method "makeText" "(~Context;II)~Toast;" (context res-id duration) (:public :static)
    (java-return (dex-invoke-static :self "makeText" "(~Context;~CharSequence;I)~Toast;" context
                   (dex-invoke-virtual context "~Context;" "getText" "(I)~CharSequence;" res-id) duration)))
  (:method "show" "()V" () (:public)
    (dex-invoke-static "~Log;" "i" "(~String;~String;)I" (dex-const-string "Toast")
      (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;" (java-field "text"))))
  (:method "cancel" "()V" () (:public))
  (:set "setText" "text" s)
  (:method "setText" "(I)V" (res-id) (:public))
  (:set "setDuration" "duration" duration)
  (:get "getDuration" "duration")
  (:method "setGravity" "(III)V" (gravity x-offset y-offset) (:public))
  (:set "setView" "view" view)
  (:get "getView" "view"))
(java-class "Landroid/widget/ToggleButton;"
  (:super "~CompoundButton;" :access (:public) :source t)
  (:fields "~CharSequence;" (:private) "textOn" "textOff")
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~CompoundButton;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "textOn" (dex-const-string "ON"))
    (java-set-field "textOff" (dex-const-string "OFF"))
    (java-self "syncText" this))
  (:method "setChecked" "(Z)V" (checked) (:public)
    (dex-invoke-super this "~CompoundButton;" "setChecked" "(Z)V" checked)
    (java-self "syncText" this))
  (:method "syncText" "()V" () (:private)
    (let ((t% (if (dex-if-nez (dex-invoke-virtual this :self "isChecked" "()Z"))
                (java-field "textOn")
                (java-field "textOff"))))
      (when (dex-if-nez t%) (dex-invoke-virtual this :self "setText" "(~CharSequence;)V" t%))))
  (:get "getTextOn" "textOn")
  (:set "setTextOn" "textOn" text-on)
  (:get "getTextOff" "textOff")
  (:set "setTextOff" "textOff" text-off)
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~VideoView;"
  (:super "~SurfaceView;" :interfaces ("~MediaController$MediaPlayerControl;") :access (:public) :source t)
  (:field "MEDIA_ERROR_UNKNOWN" "I" (:private :static :final) 1)
  (:field "MEDIA_ERROR_UNSUPPORTED" "I" (:private :static :final) -1010)
  (:field "uri" "~Uri;" (:private))
  (:field "controller" "~MediaController;" (:private))
  (:field "onCompletion" "Landroid/media/MediaPlayer$OnCompletionListener;" (:private))
  (:field "onError" "Landroid/media/MediaPlayer$OnErrorListener;" (:private))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~SurfaceView;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (dex-invoke-virtual this :self "setFocusable" "(Z)V" 1)
    (dex-invoke-virtual this :self "setFocusableInTouchMode" "(Z)V" 1))
  (:method "resolveAdjustedSize" "(II)I" (desired-size measure-spec) (:public)
    (java-return (dex-invoke-static "~View;" "getDefaultSize" "(II)I" desired-size measure-spec)))
  (:method "setVideoPath" "(~String;)V" (path) (:public)
    (dex-invoke-virtual this :self "setVideoURI" "(~Uri;)V"
      (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" path)))
  (:method "setVideoURI" "(~Uri;)V" (uri) (:public)
    (dex-invoke-virtual this :self "setVideoURI" "(~Uri;~Map;)V" uri 0))
  (:method "setVideoURI" "(~Uri;~Map;)V" (uri headers) (:public)
    (java-set-field "uri" uri)
    (when (dex-if-nez uri)
      (dex-invoke-virtual this :self "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-virtual :self "failOpen" "()V") this))))
  (:method "failOpen" "()V" () (:private)
    (when (dex-if-eqz (java-field "uri")) (java-return))
    (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "VideoView")
      (java-string "Unable to play video: " ("~Object;" (java-field "uri")) ": no media player"))
    (when (and
            (dex-if-nez (java-field "onError"))
            (dex-if-nez (dex-invoke-interface (java-field "onError")
                          "Landroid/media/MediaPlayer$OnErrorListener;" "onError" "(~MediaPlayer;II)Z" 0
                          (java-sget "MEDIA_ERROR_UNKNOWN") (java-sget "MEDIA_ERROR_UNSUPPORTED"))))
      (java-return))
    (when (dex-if-nez (java-field "onCompletion"))
      (dex-invoke-interface (java-field "onCompletion") "Landroid/media/MediaPlayer$OnCompletionListener;"
        "onCompletion" "(~MediaPlayer;)V" 0)))
  (:method "setAudioFocusRequest" "(I)V" (focus-gain) (:public))
  (:method "stopPlayback" "()V" () (:public) (java-set-field "uri" 0))
  (:method "setMediaController" "(~MediaController;)V" (controller) (:public)
    (when (dex-if-nez (java-field "controller"))
      (dex-invoke-virtual (java-field "controller") "~MediaController;" "hide" "()V"))
    (java-set-field "controller" controller)
    (when (dex-if-nez controller)
      (progn
        (dex-invoke-virtual controller "~MediaController;" "setMediaPlayer"
          "(~MediaController$MediaPlayerControl;)V" this)
        (dex-invoke-virtual controller "~MediaController;" "setAnchorView" "(~View;)V" this))))
  (:method "setOnPreparedListener" "(Landroid/media/MediaPlayer$OnPreparedListener;)V" (l) (:public))
  (:set "setOnCompletionListener" "onCompletion" l)
  (:set "setOnErrorListener" "onError" l)
  (:method "setOnInfoListener" "(Landroid/media/MediaPlayer$OnInfoListener;)V" (l) (:public))
  (:method "onTouchEvent" "(~MotionEvent;)Z" (ev) (:public)
    (when (and
            (dex-if-eq (dex-invoke-virtual ev "~MotionEvent;" "getActionMasked" "()I")
              (dex-sget "~MotionEvent;" "ACTION_DOWN" "I"))
            (dex-if-nez (java-field "controller")))
      (if (dex-if-nez (dex-invoke-virtual (java-field "controller") "~MediaController;" "isShowing" "()Z"))
        (dex-invoke-virtual (java-field "controller") "~MediaController;" "hide" "()V")
        (dex-invoke-virtual (java-field "controller") "~MediaController;" "show" "()V")))
    (java-return (dex-invoke-super this "~SurfaceView;" "onTouchEvent" "(~MotionEvent;)Z" ev)))
  (:method "start" "()V" () (:public))
  (:method "pause" "()V" () (:public))
  (:method "suspend" "()V" () (:public))
  (:method "resume" "()V" () (:public)
    (when (dex-if-nez (java-field "uri"))
      (dex-invoke-virtual this :self "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-virtual :self "failOpen" "()V") this))))
  (:method "getDuration" "()I" () (:public) (java-return -1))
  (:method "getCurrentPosition" "()I" () (:public) (java-return 0))
  (:method "seekTo" "(I)V" (msec) (:public))
  (:method "isPlaying" "()Z" () (:public) (java-return 0))
  (:method "getBufferPercentage" "()I" () (:public) (java-return 0))
  (:method "canPause" "()Z" () (:public) (java-return 0))
  (:method "canSeekBackward" "()Z" () (:public) (java-return 0))
  (:method "canSeekForward" "()Z" () (:public) (java-return 0))
  (:method "getAudioSessionId" "()I" () (:public) (java-return 0))
  (:method "getAccessibilityClassName" "()~CharSequence;" () (:public)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getName" "()~String;"))))
(java-class "~WrapperListAdapter;"
  (:super "~Object;" :interfaces ("~ListAdapter;") :access (:public :abstract :interface) :source t)
  (:method "getWrappedAdapter" "()~ListAdapter;" () (:public :abstract)))
(java-class "~InlinePresentationSpec;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:fields "~Size;" (:private :final) "min" "max")
  (:field "style" "~Bundle;" (:private :final))
  (:method "<init>" "(~Size;~Size;~Bundle;)V" (min max style) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "min" min)
    (java-set-field "max" max)
    (java-set-field "style" style))
  (:get "getMinSize" "min")
  (:get "getMaxSize" "max")
  (:get "getStyle" "style")
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this)))
(java-class "~InlinePresentationSpec$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~InlinePresentationSpec;")
  (:fields "~Size;" (:private :final) "min" "max")
  (:field "style" "~Bundle;" (:private))
  (:method "<init>" "(~Size;~Size;)V" (min-size max-size) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "style" (dex-sget-object "~Bundle;" "EMPTY" "~Bundle;"))
    (java-set-field "min" min-size)
    (java-set-field "max" max-size))
  (:method "setStyle" "(~Bundle;)~InlinePresentationSpec$Builder;" (style) (:public)
    (java-set-field "style" style)
    (java-return this))
  (:method "build" "()~InlinePresentationSpec;" () (:public)
    (java-return (java-new "~InlinePresentationSpec;" "(~Size;~Size;~Bundle;)V" (java-field "min")
                   (java-field "max") (java-field "style")))))
