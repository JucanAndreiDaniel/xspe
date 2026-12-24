;;;; android-graphics.lisp - Java classes of android-graphics, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/content/" "ContentResolver" "Context")
  ("android/content/res/" "AssetManager" "ColorStateList" "Resources" "Resources$NotFoundException"
    "Resources$Theme" "TypedArray" "XmlResourceParser")
  ("android/graphics/" "Bitmap" "Bitmap$1" "Bitmap$CompressFormat" "Bitmap$Config" "BitmapFactory"
    "BitmapFactory$Options" "BitmapShader" "BlendMode" "BlurMaskFilter" "BlurMaskFilter$Blur" "Canvas"
    "Canvas$EdgeType" "Canvas$VertexMode" "Color" "ColorFilter" "ColorMatrix" "ColorSpace" "ColorSpace$Model"
    "ColorSpace$Named" "ColorSpace$RenderIntent" "ColorSpace$Rgb" "ColorSpace$Rgb$TransferParameters"
    "DashPathEffect" "DrawFilter" "ImageDecoder" "ImageDecoder$1" "ImageDecoder$2" "ImageDecoder$3"
    "ImageDecoder$4" "ImageDecoder$ImageInfo" "ImageDecoder$OnHeaderDecodedListener" "ImageDecoder$Source"
    "ImageFormat" "Insets" "LinearGradient" "MaskFilter" "Matrix" "Matrix$1" "Matrix$ScaleToFit" "Movie"
    "NinePatch" "Outline" "Paint" "Paint$Align" "Paint$Cap" "Paint$FontMetrics" "Paint$FontMetricsInt"
    "Paint$Join" "Paint$Style" "Path" "Path$Direction" "Path$FillType" "Path$Op" "PathEffect" "PathMeasure"
    "Picture" "PixelFormat" "Point" "Point$1" "PointF" "PorterDuff" "PorterDuff$Mode" "PorterDuffColorFilter"
    "RadialGradient" "RecordingCanvas" "Rect" "Rect$1" "RectF" "Region" "Region$Op" "RenderEffect"
    "RenderNode" "RenderNode$PositionUpdateListener" "Shader" "Shader$TileMode" "SurfaceTexture"
    "SurfaceTexture$OnFrameAvailableListener" "SweepGradient" "Typeface" "Typeface$Builder"
    "Typeface$CustomFallbackBuilder" "Xfermode")
  ("android/graphics/drawable/" "AdaptiveIconDrawable" "Animatable" "Animatable2"
    "Animatable2$AnimationCallback" "AnimatedStateListDrawable" "AnimatedVectorDrawable"
    "AnimatedVectorDrawable$1" "AnimationDrawable" "AnimationDrawable$AnimationState" "BitmapDrawable"
    "ClipDrawable" "ColorDrawable" "ColorDrawable$1" "ColorStateListDrawable" "ColorStateListDrawable$1"
    "Drawable" "Drawable$1" "Drawable$Callback" "Drawable$ConstantState" "Drawable$Copy" "DrawableContainer"
    "DrawableContainer$DrawableContainerState" "DrawableWrapper" "DrawableXml" "GradientDrawable"
    "GradientDrawable$1" "GradientDrawable$Orientation" "Icon" "InsetDrawable" "InsetDrawable$1"
    "LayerDrawable" "LayerDrawable$1" "LayerDrawable$Layer" "NinePatchDrawable" "PaintDrawable"
    "RippleDrawable" "RotateDrawable" "ScaleDrawable" "ShapeDrawable" "ShapeDrawable$ShaderFactory"
    "StateListDrawable" "StateListDrawable$StateListState" "TransitionDrawable" "VectorDrawable"
    "VectorDrawable$Group" "VectorDrawable$VPath")
  ("android/graphics/drawable/shapes/" "OvalShape" "RectShape" "RoundRectShape" "Shape")
  ("android/graphics/fonts/" "Font" "Font$Builder" "FontFamily" "FontFamily$Builder" "FontStyle"
    "FontVariationAxis")
  ("android/graphics/pdf/" "PdfDocument" "PdfDocument$Page" "PdfDocument$PageCanvas" "PdfDocument$PageInfo"
    "PdfDocument$PageInfo$Builder")
  ("android/graphics/text/" "LineBreakConfig" "LineBreakConfig$Builder" "MeasuredText" "MeasuredText$Builder")
  ("android/net/" "Uri")
  ("android/os/" "Handler" "LocaleList" "Parcel" "Parcelable" "Parcelable$Creator" "SystemClock")
  ("android/text/" "TextUtils")
  ("android/util/" "AttributeSet" "DisplayMetrics" "Log" "Size" "StateSet" "TypedValue" "Xml")
  ("android/view/" "Gravity")
  ("java/io/" "File" "FileDescriptor" "FileInputStream" "IOException" "InputStream" "OutputStream")
  ("java/lang/" "ArrayIndexOutOfBoundsException" "Boolean" "CharSequence" "Character" "Double" "Enum"
    "Exception" "Float" "IllegalArgumentException" "IllegalStateException" "Integer" "Long" "Math" "Object"
    "Runnable" "RuntimeException" "String" "System")
  ("java/lang/ref/" "Cleaner" "WeakReference")
  ("java/nio/" "Buffer" "ByteBuffer" "IntBuffer")
  ("java/nio/file/" "Files" "OpenOption")
  ("java/util/" "ArrayList" "Arrays" "Collection" "Collections" "HashMap" "List" "Locale" "Set")
  ("java/util/concurrent/" "ConcurrentHashMap" "ConcurrentLinkedQueue")
  ("java/util/concurrent/atomic/" "AtomicInteger")
  ("java/util/function/" "DoubleUnaryOperator")
  ("org/xmlpull/v1/" "XmlPullParser" "XmlPullParserException")
  ("snx/android/" "Apk" "Main")
  ("snx/android/hwui/" "DisplayList" "DisplayList$Writer" "Image" "Pdf" "Text"))
(java-class "~Bitmap;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:const "DENSITY_NONE" 0)
  (:field "IDS" "~AtomicInteger;" (:private :static :final))
  (:field "id" "I" (:private :final))
  (:fields "I" (:private) "width" "height")
  (:field "pixels" "[I" (:private))
  (:field "config" "~Bitmap$Config;" (:private))
  (:fields "Z" (:private) "hasAlpha" "mutable" "recycled" "premultiplied")
  (:fields "I" (:private) "density" "generation")
  (:field "drawing" "~DisplayList;" (:private))
  (:field "pixelsDirty" "Z" (:private))
  (:field "FREED" "~ConcurrentLinkedQueue;" (:private :static :final))
  (:field "CLEANER" "~Cleaner;" (:private :static :final))
  (:field "colorSpace" "~ColorSpace;" (:private))
  (:field "ninePatchChunk" "[B")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(II~Bitmap$Config;)V" (width height config) (:private :constructor)
    (dex-invoke-direct this :self "<init>" "(II~Bitmap$Config;[I)V" width height config 0))
  (:method "<init>" "(II~Bitmap$Config;[I)V" (width height config pixels) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "id" (dex-invoke-virtual (java-sget "IDS") "~AtomicInteger;" "getAndIncrement" "()I"))
    (java-set-field "hasAlpha" 1)
    (java-set-field "mutable" 1)
    (java-set-field "premultiplied" 1)
    (java-set-field "density" (dex-sget "~DisplayMetrics;" "DENSITY_DEVICE_STABLE" "I"))
    (java-set-field "colorSpace"
      (dex-invoke-static "~ColorSpace;" "get" "(~ColorSpace$Named;)~ColorSpace;"
        (dex-sget-object "~ColorSpace$Named;" "SRGB" "~ColorSpace$Named;")))
    (when (or (dex-if-lez width) (dex-if-lez height))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "width and height must be > 0"))))
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "config" (if (dex-if-nez config)
                               config
                               (dex-sget-object "~Bitmap$Config;" "ARGB_8888" "~Bitmap$Config;")))
    (java-set-field "pixels" (if (dex-if-nez pixels) pixels (dex-new-array "[I" (dex-mul-int width height))))
    (let ((freed-id (java-field "id")))
      (dex-invoke-virtual (java-sget "CLEANER") "~Cleaner;" "register"
        "(~Object;~Runnable;)Ljava/lang/ref/Cleaner$Cleanable;" this
        (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$new$0" "(I)V") freed-id))))
  (:method "ofPixels" "([III~Bitmap$Config;Z)~Bitmap;" (pixels width height config mutable) (:static)
    (when (dex-if-ne (dex-array-length pixels) (dex-mul-int width height))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "the pixels are not width * height"))))
    (let ((b (java-new :self "(II~Bitmap$Config;[I)V" width height config pixels)))
      (dex-iput-boolean b :self "mutable" "Z" mutable)
      (java-self "markPixels" b)
      (java-return b)))
  (:method "takeFreed" "()[I" () (:public :static)
    (let ((ids (java-new "~ArrayList;" "()V")))
      (let* ((i 0))
        (java-loop ((dex-if-nez (setq i (dex-check-cast "~Integer;"
                                          (dex-invoke-virtual (java-sget "FREED") "~ConcurrentLinkedQueue;"
                                            "poll" "()~Object;")))))
          (dex-invoke-virtual ids "~ArrayList;" "add" "(~Object;)Z" i)))
      (let ((out (dex-new-array "[I" (dex-invoke-virtual ids "~ArrayList;" "size" "()I"))))
        (let* ((k 0))
          (java-loop ((dex-if-lt k (dex-array-length out)) (setq k (dex-add-int k 1)))
            (let* ((%array-5 out) (%index-6 k))
              (dex-aput %array-5 %index-6
                (dex-invoke-virtual
                  (dex-check-cast "~Integer;" (dex-invoke-virtual ids "~ArrayList;" "get" "(I)~Object;" k))
                  "~Integer;" "intValue" "()I")))))
        (java-return out))))
  (:method "markPixels" "()V" () (:private)
    (java-set-field "pixelsDirty" 1)
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "takePixels" "()[I" () (:public)
    (when (not (dex-if-nez (java-field "pixelsDirty"))) (java-return 0))
    (java-set-field "pixelsDirty" 0)
    (java-return (java-field "pixels")))
  (:get "id" "id")
  (:get "generation" "generation")
  (:get "pixels" "pixels")
  (:get "drawingOrNull" "drawing")
  (:method "drawing" "()~DisplayList;" () ()
    (when (dex-if-eqz (java-field "drawing")) (java-set-field "drawing" (java-new "~DisplayList;" "()V")))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1))
    (java-return (java-field "drawing")))
  (:method "createBitmap" "(II~Bitmap$Config;)~Bitmap;" (width height config) (:public :static)
    (java-return (java-new :self "(II~Bitmap$Config;)V" width height config)))
  (:method "createBitmap" "(II~Bitmap$Config;Z)~Bitmap;" (width height config has-alpha) (:public :static)
    (let ((b (java-new :self "(II~Bitmap$Config;)V" width height config)))
      (dex-iput-boolean b :self "hasAlpha" "Z" has-alpha)
      (java-return b)))
  (:method "createBitmap" "(II~Bitmap$Config;Z~ColorSpace;)~Bitmap;"
      (width height config has-alpha color-space) (:public :static)
    (let ((b (dex-invoke-static :self "createBitmap" "(II~Bitmap$Config;Z)~Bitmap;" width height config
               has-alpha)))
      (when (dex-if-nez color-space) (dex-iput-object b :self "colorSpace" "~ColorSpace;" color-space))
      (java-return b)))
  (:method "createBitmap" "(~DisplayMetrics;II~Bitmap$Config;)~Bitmap;" (display width height config)
      (:public :static)
    (java-return (dex-invoke-static :self "createBitmap" "(II~Bitmap$Config;)~Bitmap;" width height config)))
  (:method "createBitmap" "(~DisplayMetrics;II~Bitmap$Config;Z~ColorSpace;)~Bitmap;"
      (display width height config has-alpha color-space) (:public :static)
    (java-return (dex-invoke-static :self "createBitmap" "(II~Bitmap$Config;Z~ColorSpace;)~Bitmap;" width
                   height config has-alpha color-space)))
  (:method "createBitmap" "([III~Bitmap$Config;)~Bitmap;" (colors width height config) (:public :static)
    (java-return (dex-invoke-static :self "createBitmap" "([IIIII~Bitmap$Config;)~Bitmap;" colors 0 width
                   width height config)))
  (:method "createBitmap" "([IIIII~Bitmap$Config;)~Bitmap;" (colors offset stride width height config)
      (:public :static)
    (let ((b (java-new :self "(II~Bitmap$Config;)V" width height config)))
      (java-self "setPixels" b colors offset stride 0 0 width height)
      (dex-iput-boolean b :self "mutable" "Z" 0)
      (java-return b)))
  (:method "createBitmap" "(~Bitmap;)~Bitmap;" (src) (:public :static)
    (java-return (dex-invoke-static :self "createBitmap" "(~Bitmap;IIII)~Bitmap;" src 0 0
                   (dex-iget src :self "width" "I") (dex-iget src :self "height" "I"))))
  (:method "createBitmap" "(~Bitmap;IIII)~Bitmap;" (src x y width height) (:public :static)
    (java-return (dex-invoke-static :self "createBitmap" "(~Bitmap;IIII~Matrix;Z)~Bitmap;" src x y width
                   height 0 0)))
  (:method "createBitmap" "(~Bitmap;IIII~Matrix;Z)~Bitmap;" (src x y width height m filter) (:public :static)
    (let ((bounds (java-new "~RectF;" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0)
                    (dex-int-to-float width) (dex-int-to-float height))))
      (when (dex-if-nez m) (dex-invoke-virtual m "~Matrix;" "mapRect" "(~RectF;)Z" bounds))
      (let ((w (dex-invoke-static "~Math;" "max" "(II)I" 1
                 (dex-invoke-static "~Math;" "round" "(F)I"
                   (dex-invoke-virtual bounds "~RectF;" "width" "()F")))))
        (let ((h (dex-invoke-static "~Math;" "max" "(II)I" 1
                   (dex-invoke-static "~Math;" "round" "(F)I"
                     (dex-invoke-virtual bounds "~RectF;" "height" "()F")))))
          (let ((b (java-new :self "(II~Bitmap$Config;)V" w h
                     (dex-iget-object src :self "config" "~Bitmap$Config;"))))
            (dex-iput-boolean b :self "hasAlpha" "Z" (dex-iget-boolean src :self "hasAlpha" "Z"))
            (let ((c (java-new "~Canvas;" "(~Bitmap;)V" b)))
              (dex-invoke-virtual c "~Canvas;" "translate" "(FF)V"
                (dex-neg-float (dex-iget bounds "~RectF;" "left" "F"))
                (dex-neg-float (dex-iget bounds "~RectF;" "top" "F")))
              (when (dex-if-nez m) (dex-invoke-virtual c "~Canvas;" "concat" "(~Matrix;)V" m))
              (dex-invoke-virtual c "~Canvas;" "drawBitmap" "(~Bitmap;~Rect;~RectF;~Paint;)V" src
                (java-new "~Rect;" "(IIII)V" x y (dex-add-int x width) (dex-add-int y height))
                (java-new "~RectF;" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0)
                  (dex-int-to-float width) (dex-int-to-float height))
                (if (dex-if-nez filter)
                  (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I"))
                  0))
              (java-return b)))))))
  (:method "createScaledBitmap" "(~Bitmap;IIZ)~Bitmap;" (src dst-width dst-height filter) (:public :static)
    (let ((b (java-new :self "(II~Bitmap$Config;)V" dst-width dst-height
               (dex-iget-object src :self "config" "~Bitmap$Config;"))))
      (dex-iput-boolean b :self "hasAlpha" "Z" (dex-iget-boolean src :self "hasAlpha" "Z"))
      (dex-invoke-virtual (java-new "~Canvas;" "(~Bitmap;)V" b) "~Canvas;" "drawBitmap"
        "(~Bitmap;~Rect;~RectF;~Paint;)V" src 0
        (java-new "~RectF;" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float dst-width)
          (dex-int-to-float dst-height))
        (if (dex-if-nez filter) (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I")) 0))
      (java-return b)))
  (:method "createBitmap" "(~Picture;)~Bitmap;" (source) (:public :static)
    (java-return (dex-invoke-static :self "createBitmap" "(~Picture;II~Bitmap$Config;)~Bitmap;" source
                   (dex-invoke-virtual source "~Picture;" "getWidth" "()I")
                   (dex-invoke-virtual source "~Picture;" "getHeight" "()I")
                   (dex-sget-object "~Bitmap$Config;" "ARGB_8888" "~Bitmap$Config;"))))
  (:method "createBitmap" "(~Picture;II~Bitmap$Config;)~Bitmap;" (source width height config)
      (:public :static)
    (let ((b (java-new :self "(II~Bitmap$Config;)V" (dex-invoke-static "~Math;" "max" "(II)I" 1 width)
               (dex-invoke-static "~Math;" "max" "(II)I" 1 height) config)))
      (dex-invoke-virtual (java-new "~Canvas;" "(~Bitmap;)V" b) "~Canvas;" "drawPicture" "(~Picture;)V" source)
      (java-return b)))
  (:get "getWidth" "width")
  (:get "getHeight" "height")
  (:method "getScaledWidth" "(I)I" (target-density) (:public)
    (java-return (if (or (dex-if-eqz (java-field "density")) (dex-if-eqz target-density))
                   (java-field "width")
                   (dex-div-int
                     (dex-add-int (dex-mul-int (java-field "width") target-density)
                       (dex-shr-int (java-field "density") 1)) (java-field "density")))))
  (:method "getScaledHeight" "(I)I" (target-density) (:public)
    (java-return (if (or (dex-if-eqz (java-field "density")) (dex-if-eqz target-density))
                   (java-field "height")
                   (dex-div-int
                     (dex-add-int (dex-mul-int (java-field "height") target-density)
                       (dex-shr-int (java-field "density") 1)) (java-field "density")))))
  (:method "getScaledWidth" "(~Canvas;)I" (canvas) (:public)
    (java-return (dex-invoke-virtual this :self "getScaledWidth" "(I)I"
                   (dex-invoke-virtual canvas "~Canvas;" "getDensity" "()I"))))
  (:method "getScaledHeight" "(~Canvas;)I" (canvas) (:public)
    (java-return (dex-invoke-virtual this :self "getScaledHeight" "(I)I"
                   (dex-invoke-virtual canvas "~Canvas;" "getDensity" "()I"))))
  (:get "getDensity" "density")
  (:set "setDensity" "density" density)
  (:get "getConfig" "config" (:public :final))
  (:method "getRowBytes" "()I" () (:public) (java-return (dex-mul-int (java-field "width") 4)))
  (:method "getByteCount" "()I" () (:public :final)
    (java-return (dex-mul-int (dex-mul-int (java-field "width") (java-field "height")) 4)))
  (:method "getAllocationByteCount" "()I" () (:public :final) (java-return (java-self "getByteCount" this)))
  (:get "hasAlpha" "hasAlpha" (:public :final))
  (:set "setHasAlpha" "hasAlpha" has-alpha)
  (:method "hasMipMap" "()Z" () (:public :final) (java-return 0))
  (:method "setHasMipMap" "(Z)V" (has-mip-map) (:public :final))
  (:get "isMutable" "mutable" (:public :final))
  (:get "isPremultiplied" "premultiplied" (:public :final))
  (:set "setPremultiplied" "premultiplied" premultiplied (:public :final))
  (:get "getNinePatchChunk" "ninePatchChunk")
  (:method "getHardwareBuffer" "()Landroid/hardware/HardwareBuffer;" () (:public)
    (when (or
            (dex-if-ne (java-field "config") (dex-sget-object "~Bitmap$Config;" "HARDWARE" "~Bitmap$Config;"))
            (dex-if-nez (java-field "recycled")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Bitmap is not a HARDWARE bitmap"))))
    (java-return 0))
  (:get "getColorSpace" "colorSpace" (:public :final))
  (:set "setColorSpace" "colorSpace" color-space)
  (:method "recycle" "()V" () (:public) (java-set-field "recycled" 1))
  (:get "isRecycled" "recycled" (:public :final))
  (:get "getGenerationId" "generation")
  (:method "prepareToDraw" "()V" () (:public))
  (:method "setWidth" "(I)V" (width) (:public)
    (java-self "reconfigure" this width (java-field "height") (java-field "config")))
  (:method "setHeight" "(I)V" (height) (:public)
    (java-self "reconfigure" this (java-field "width") height (java-field "config")))
  (:set "setConfig" "config" config)
  (:method "reconfigure" "(II~Bitmap$Config;)V" (width height config) (:public)
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "config" config)
    (when (dex-if-lt (dex-array-length (java-field "pixels")) (dex-mul-int width height))
      (java-set-field "pixels" (dex-new-array "[I" (dex-mul-int width height))))
    (java-self "markPixels" this))
  (:method "getPixel" "(II)I" (x y) (:public)
    (java-return (dex-aget (java-field "pixels") (dex-add-int (dex-mul-int y (java-field "width")) x))))
  (:method "getColor" "(II)~Color;" (x y) (:public)
    (java-return (dex-invoke-static "~Color;" "valueOf" "(I)~Color;" (java-self "getPixel" this x y))))
  (:method "setPixel" "(III)V" (x y color) (:public)
    (let* ((%array-1 (java-field "pixels")) (%index-2 (dex-add-int (dex-mul-int y (java-field "width")) x)))
      (dex-aput %array-1 %index-2 color))
    (java-self "markPixels" this))
  (:method "getPixels" "([IIIIIII)V" (out offset stride x y width height) (:public)
    (let* ((row 0))
      (java-loop ((dex-if-lt row height) (setq row (dex-add-int row 1)))
        (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "pixels")
          (dex-add-int (dex-mul-int (dex-add-int y row) (java-field "width")) x) out
          (dex-add-int offset (dex-mul-int row stride)) width))))
  (:method "setPixels" "([IIIIIII)V" (in offset stride x y width height) (:public)
    (let* ((row 0))
      (java-loop ((dex-if-lt row height) (setq row (dex-add-int row 1)))
        (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" in
          (dex-add-int offset (dex-mul-int row stride)) (java-field "pixels")
          (dex-add-int (dex-mul-int (dex-add-int y row) (java-field "width")) x) width)))
    (java-self "markPixels" this))
  (:method "eraseColor" "(I)V" (c) (:public)
    (dex-invoke-static "~Arrays;" "fill" "([II)V" (java-field "pixels") c)
    (when (dex-if-nez (java-field "drawing"))
      (dex-invoke-virtual (java-field "drawing") "~DisplayList;" "clear" "()V"))
    (java-self "markPixels" this))
  (:method "eraseColor" "(J)V" (color) (:public)
    (dex-invoke-virtual this :self "eraseColor" "(I)V" (dex-invoke-static "~Color;" "toArgb" "(J)I" color)))
  (:method "copyPixelsToBuffer" "(~Buffer;)V" (dst) (:public)
    :form
    (let ((ib 0))
      (block method
        (when (java-instance ib "~IntBuffer;" dst)
          (progn
            (java-for-each (p "[I" (java-field "pixels"))
              (dex-invoke-virtual ib "~IntBuffer;" "put" "(I)~IntBuffer;" p))
            (java-return)))
        (let ((b (dex-check-cast "~ByteBuffer;" dst)))
          (java-for-each (p-2 "[I" (java-field "pixels"))
            (dex-invoke-virtual b "~ByteBuffer;" "put" "(B)~ByteBuffer;"
              (dex-int-to-byte (dex-shr-int p-2 16)))
            (dex-invoke-virtual b "~ByteBuffer;" "put" "(B)~ByteBuffer;" (dex-int-to-byte (dex-shr-int p-2 8)))
            (dex-invoke-virtual b "~ByteBuffer;" "put" "(B)~ByteBuffer;" (dex-int-to-byte p-2))
            (dex-invoke-virtual b "~ByteBuffer;" "put" "(B)~ByteBuffer;"
              (dex-int-to-byte (dex-ushr-int p-2 24))))))))
  (:method "copyPixelsFromBuffer" "(~Buffer;)V" (src) (:public)
    :form
    (let ((ib 0))
      (block method
        (if (java-instance ib "~IntBuffer;" src)
          (dex-invoke-virtual ib "~IntBuffer;" "get" "([III)~IntBuffer;" (java-field "pixels") 0
            (dex-invoke-static "~Math;" "min" "(II)I" (dex-array-length (java-field "pixels"))
              (dex-invoke-virtual ib "~IntBuffer;" "remaining" "()I")))
          (let ((b (dex-check-cast "~ByteBuffer;" src)))
            (let* ((i 0))
              (java-loop ((and
                            (dex-if-lt i (dex-array-length (java-field "pixels")))
                            (dex-if-ge (dex-invoke-virtual b "~ByteBuffer;" "remaining" "()I") 4))
                          (setq i (dex-add-int i 1)))
                (let ((r (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "get" "()B") 255)))
                  (let ((g (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "get" "()B") 255)))
                    (let ((bl (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "get" "()B") 255)))
                      (let ((a (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "get" "()B") 255)))
                        (let* ((%array-3 (java-field "pixels")) (%index-4 i))
                          (dex-aput %array-3 %index-4
                            (dex-or-int
                              (dex-or-int (dex-or-int (dex-shl-int a 24) (dex-shl-int r 16)) (dex-shl-int g 8))
                              bl)))))))))))
        (java-self "markPixels" this))))
  (:method "copy" "(~Bitmap$Config;Z)~Bitmap;" (config is-mutable) (:public)
    (let ((b (dex-invoke-static :self "createBitmap" "(~Bitmap;IIII~Matrix;Z)~Bitmap;" this 0 0
               (java-field "width") (java-field "height") 0 0)))
      (dex-iput-object b :self "config" "~Bitmap$Config;" config)
      (dex-iput-boolean b :self "mutable" "Z" is-mutable)
      (java-return b)))
  (:method "extractAlpha" "()~Bitmap;" () (:public)
    (let ((b (java-new :self "(II~Bitmap$Config;)V" (java-field "width") (java-field "height")
               (dex-sget-object "~Bitmap$Config;" "ALPHA_8" "~Bitmap$Config;"))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length (java-field "pixels"))) (setq i (dex-add-int i 1)))
          (let* ((%array-3 (dex-iget-object b :self "pixels" "[I")) (%index-4 i))
            (dex-aput %array-3 %index-4 (dex-and-int (dex-aget (java-field "pixels") i) -16777216)))))
      (java-self "markPixels" b)
      (java-return b)))
  (:method "sameAs" "(~Bitmap;)Z" (other) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (dex-if-nez other)
                            (dex-if-eq (dex-iget other :self "width" "I") (java-field "width")))
                          (dex-if-eq (dex-iget other :self "height" "I") (java-field "height")))
                        (dex-if-nez (dex-invoke-static "~Arrays;" "equals" "([I[I)Z"
                                      (dex-iget-object other :self "pixels" "[I") (java-field "pixels")))))))
  (:method "compress" "(~Bitmap$CompressFormat;I~OutputStream;)Z" (format quality stream) (:public)
    (when (dex-if-eqz stream) (dex-throw (java-new "Ljava/lang/NullPointerException;" "()V")))
    (when (or (dex-if-ltz quality) (dex-if-gt quality 100))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "quality must be 0..100"))))
    (when (dex-if-nez (java-field "recycled"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Can't compress a recycled bitmap"))))
    (when (and
            (dex-if-ne format (dex-sget-object "~Bitmap$CompressFormat;" "PNG" "~Bitmap$CompressFormat;"))
            (dex-if-ne format (dex-sget-object "~Bitmap$CompressFormat;" "JPEG" "~Bitmap$CompressFormat;")))
      (progn
        (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "Bitmap")
          (java-string "snx: compress to " ("~Object;" format) " is not implemented (no WebP encoder)"))
        (java-return 0)))
    (let ((jpeg (b2i (dex-if-eq format (dex-sget-object "~Bitmap$CompressFormat;" "JPEG"
                                         "~Bitmap$CompressFormat;")))))
      (let ((file (dex-invoke-static "~Image;" "encode" "([IIIIIZ)[B" (java-field "pixels")
                    (java-field "width") (java-field "height")
                    (if (dex-if-nez jpeg) (dex-sget "~Image;" "JPEG" "I") (dex-sget "~Image;" "PNG" "I"))
                    quality (b2i (and (dex-if-nez (java-field "hasAlpha")) (not (dex-if-nez jpeg)))))))
        (when (dex-if-eqz file) (java-return 0))
        (dex-try
          (progn (dex-invoke-virtual stream "~OutputStream;" "write" "([B)V" file) (java-return 1))
          (:catch ("~IOException;") e (java-return 0))))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (p flags) (:public)
    (dex-invoke-virtual p "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "IDS" (java-new "~AtomicInteger;" "(I)V" 1))
    (java-sput "FREED" (java-new "~ConcurrentLinkedQueue;" "()V"))
    (java-sput "CLEANER" (dex-invoke-static "~Cleaner;" "create" "()~Cleaner;"))
    (java-sput "CREATOR" (java-new "~Bitmap$1;" "()V")))
  (:method "lambda$new$0" "(I)V" (freed-id) (:private :static :synthetic)
    (dex-invoke-virtual (java-sget "FREED") "~ConcurrentLinkedQueue;" "add" "(~Object;)Z"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" freed-id))))
(java-class "~Bitmap$Config;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Bitmap;")
  (:enums "ALPHA_8" "RGB_565" "ARGB_4444" "ARGB_8888" "RGBA_F16" "HARDWARE" "RGBA_1010102")
  (:field "$VALUES" "[~Bitmap$Config;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "ALPHA_8" :self (java-new :self "(~String;I)V" (dex-const-string "ALPHA_8") 0))
    (dex-sput-object :self "RGB_565" :self (java-new :self "(~String;I)V" (dex-const-string "RGB_565") 1))
    (dex-sput-object :self "ARGB_4444" :self (java-new :self "(~String;I)V" (dex-const-string "ARGB_4444") 2))
    (dex-sput-object :self "ARGB_8888" :self (java-new :self "(~String;I)V" (dex-const-string "ARGB_8888") 3))
    (dex-sput-object :self "RGBA_F16" :self (java-new :self "(~String;I)V" (dex-const-string "RGBA_F16") 4))
    (dex-sput-object :self "HARDWARE" :self (java-new :self "(~String;I)V" (dex-const-string "HARDWARE") 5))
    (dex-sput-object :self "RGBA_1010102"
      :self (java-new :self "(~String;I)V" (dex-const-string "RGBA_1010102") 6))
    (let ((%values (dex-new-array "[~Bitmap$Config;" 7)))
      (dex-aput-object %values 0 (dex-sget-object :self "ALPHA_8" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "RGB_565" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "ARGB_4444" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "ARGB_8888" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "RGBA_F16" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "HARDWARE" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "RGBA_1010102" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Bitmap$CompressFormat;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Bitmap;")
  (:enums "JPEG" "PNG" "WEBP" "WEBP_LOSSY" "WEBP_LOSSLESS")
  (:field "$VALUES" "[~Bitmap$CompressFormat;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "JPEG" :self (java-new :self "(~String;I)V" (dex-const-string "JPEG") 0))
    (dex-sput-object :self "PNG" :self (java-new :self "(~String;I)V" (dex-const-string "PNG") 1))
    (dex-sput-object :self "WEBP" :self (java-new :self "(~String;I)V" (dex-const-string "WEBP") 2))
    (dex-sput-object :self "WEBP_LOSSY"
      :self (java-new :self "(~String;I)V" (dex-const-string "WEBP_LOSSY") 3))
    (dex-sput-object :self "WEBP_LOSSLESS"
      :self (java-new :self "(~String;I)V" (dex-const-string "WEBP_LOSSLESS") 4))
    (let ((%values (dex-new-array "[~Bitmap$CompressFormat;" 5)))
      (dex-aput-object %values 0 (dex-sget-object :self "JPEG" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "PNG" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "WEBP" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "WEBP_LOSSY" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "WEBP_LOSSLESS" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Bitmap$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~Bitmap;" (in) (:public)
    (java-return (dex-check-cast "~Bitmap;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(Ljava/lang/ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~Bitmap;" (size) (:public) (java-return (dex-new-array "[~Bitmap;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~Bitmap;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~Bitmap;"))
(java-class "~BitmapFactory;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "decodeFile" "(~String;)~Bitmap;" (path-name) (:public :static)
    (java-return (dex-invoke-static :self "decodeFile" "(~String;~BitmapFactory$Options;)~Bitmap;" path-name 0)))
  (:method "decodeFile" "(~String;~BitmapFactory$Options;)~Bitmap;" (path-name opts) (:public :static)
    (dex-try-with ((in (java-new "~FileInputStream;" "(~String;)V" path-name)))
      (java-return (dex-invoke-static :self "decodeStream"
                     "(~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;" in 0 opts))
      (:catch ("~IOException;") e (java-return 0))))
  (:method "decodeResource" "(~Resources;I)~Bitmap;" (res id) (:public :static)
    (java-return (dex-invoke-static :self "decodeResource" "(~Resources;I~BitmapFactory$Options;)~Bitmap;" res
                   id 0)))
  (:method "decodeResource" "(~Resources;I~BitmapFactory$Options;)~Bitmap;" (res id opts) (:public :static)
    (let ((value (java-new "~TypedValue;" "()V")))
      (dex-try-with ((in (dex-invoke-virtual res "~Resources;" "openRawResource"
                           "(I~TypedValue;)~InputStream;" id value)))
        (java-return (java-static "decodeResourceStream" res value in 0 opts))
        (:catch ("~IOException;" "~RuntimeException;") e (java-return 0)))))
  (:method "decodeResourceStream"
      "(~Resources;~TypedValue;~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;" (res value is pad opts)
      (:public :static)
    (when (dex-if-eqz opts) (setq opts (java-new "~BitmapFactory$Options;" "()V")))
    (when (and (dex-if-eqz (dex-iget opts "~BitmapFactory$Options;" "inDensity" "I")) (dex-if-nez value))
      (let ((density (dex-iget value "~TypedValue;" "density" "I")))
        (dex-iput opts "~BitmapFactory$Options;" "inDensity" "I"
          (if (dex-if-eq density (dex-sget "~TypedValue;" "DENSITY_DEFAULT" "I"))
            (dex-sget "~DisplayMetrics;" "DENSITY_DEFAULT" "I")
            (if (dex-if-eq density (dex-sget "~TypedValue;" "DENSITY_NONE" "I")) 0 density)))))
    (when (and (dex-if-eqz (dex-iget opts "~BitmapFactory$Options;" "inTargetDensity" "I")) (dex-if-nez res))
      (dex-iput opts "~BitmapFactory$Options;" "inTargetDensity" "I"
        (dex-iget (dex-invoke-virtual res "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;")
          "~DisplayMetrics;" "densityDpi" "I")))
    (java-return (dex-invoke-static :self "decodeStream"
                   "(~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;" is pad opts)))
  (:method "decodeByteArray" "([BII)~Bitmap;" (data offset length) (:public :static)
    (java-return (dex-invoke-static :self "decodeByteArray" "([BII~BitmapFactory$Options;)~Bitmap;" data
                   offset length 0)))
  (:method "decodeByteArray" "([BII~BitmapFactory$Options;)~Bitmap;" (data offset length opts)
      (:public :static)
    (when (or
            (dex-if-ltz (dex-or-int offset length))
            (dex-if-lt (dex-sub-int (dex-array-length data) offset) length))
      (dex-throw (java-new "~ArrayIndexOutOfBoundsException;" "()V")))
    (java-return (java-static "decode" data offset length 0 opts)))
  (:method "decodeFileDescriptor" "(~FileDescriptor;)~Bitmap;" (fd) (:public :static)
    (java-return (dex-invoke-static :self "decodeFileDescriptor"
                   "(~FileDescriptor;~Rect;~BitmapFactory$Options;)~Bitmap;" fd 0 0)))
  (:method "decodeFileDescriptor" "(~FileDescriptor;~Rect;~BitmapFactory$Options;)~Bitmap;"
      (fd out-padding opts) (:public :static)
    (java-return (dex-invoke-static :self "decodeStream"
                   "(~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;"
                   (java-new "~FileInputStream;" "(~FileDescriptor;)V" fd) out-padding opts)))
  (:method "decodeStream" "(~InputStream;)~Bitmap;" (is) (:public :static)
    (java-return (dex-invoke-static :self "decodeStream"
                   "(~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;" is 0 0)))
  (:method "decodeStream" "(~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;" (is out-padding opts)
      (:public :static)
    (let ((data 0))
      (dex-try
        (setq data (if (dex-if-nez is) (dex-invoke-virtual is "~InputStream;" "readAllBytes" "()[B") 0))
        (:catch ("~IOException;") e (setq data 0)))
      (when (dex-if-eqz data)
        (progn
          (when (dex-if-nez out-padding)
            (dex-invoke-virtual out-padding "~Rect;" "set" "(IIII)V" -1 -1 -1 -1))
          (when (dex-if-nez opts)
            (progn
              (dex-iput opts "~BitmapFactory$Options;" "outWidth" "I"
                (let ((%value-1 -1))
                  (dex-iput opts "~BitmapFactory$Options;" "outHeight" "I" %value-1)
                  %value-1))
              (dex-iput-object opts "~BitmapFactory$Options;" "outMimeType" "~String;" 0)))
          (java-return 0)))
      (java-return (java-static "decode" data 0 (dex-array-length data) out-padding opts))))
  (:method "decode" "([BII~Rect;~BitmapFactory$Options;)~Bitmap;" (data offset length out-padding opts)
      (:private :static)
    (when (dex-if-nez out-padding) (dex-invoke-virtual out-padding "~Rect;" "set" "(IIII)V" -1 -1 -1 -1))
    (when (dex-if-nez opts)
      (progn
        (dex-iput opts "~BitmapFactory$Options;" "outWidth" "I"
          (let ((%value-1 -1)) (dex-iput opts "~BitmapFactory$Options;" "outHeight" "I" %value-1) %value-1))
        (dex-iput-object opts "~BitmapFactory$Options;" "outMimeType" "~String;" 0)))
    (let ((sample (if (and
                        (dex-if-nez opts)
                        (dex-if-gt (dex-iget opts "~BitmapFactory$Options;" "inSampleSize" "I") 1))
                    (dex-iget opts "~BitmapFactory$Options;" "inSampleSize" "I")
                    1)))
      (let ((bounds-only (b2i (and
                                (dex-if-nez opts)
                                (dex-if-nez (dex-iget-boolean opts "~BitmapFactory$Options;"
                                              "inJustDecodeBounds" "Z"))))))
        (let ((config (if (and
                            (dex-if-nez opts)
                            (dex-if-nez (dex-iget-object opts "~BitmapFactory$Options;" "inPreferredConfig"
                                          "~Bitmap$Config;")))
                        (dex-iget-object opts "~BitmapFactory$Options;" "inPreferredConfig" "~Bitmap$Config;")
                        (dex-sget-object "~Bitmap$Config;" "ARGB_8888" "~Bitmap$Config;"))))
          (let ((reuse (if (and (dex-if-nez opts) (not (dex-if-nez bounds-only)))
                         (dex-iget-object opts "~BitmapFactory$Options;" "inBitmap" "~Bitmap;")
                         0)))
            (let ((scale (dex-const-float #x3F800000)))
              (when (and
                      (and
                        (and
                          (and
                            (and
                              (dex-if-nez opts)
                              (dex-if-nez (dex-iget-boolean opts "~BitmapFactory$Options;" "inScaled" "Z")))
                            (dex-if-nez (dex-iget opts "~BitmapFactory$Options;" "inDensity" "I")))
                          (dex-if-nez (dex-iget opts "~BitmapFactory$Options;" "inTargetDensity" "I")))
                        (dex-if-ne (dex-iget opts "~BitmapFactory$Options;" "inDensity" "I")
                          (dex-iget opts "~BitmapFactory$Options;" "inScreenDensity" "I")))
                      (dex-if-eqz reuse))
                (setq scale (dex-div-float
                              (dex-int-to-float (dex-iget opts "~BitmapFactory$Options;" "inTargetDensity" "I"))
                              (dex-int-to-float (dex-iget opts "~BitmapFactory$Options;" "inDensity" "I")))))
              (let ((info (dex-new-array "[I" 4)))
                (let ((pixels (dex-invoke-static "~Image;" "decode" "([BIIIF[I)[I" data offset length
                                (if (dex-if-nez bounds-only) 0 sample) scale info)))
                  (when (dex-if-lez (dex-aget info 0)) (java-return 0))
                  (let ((chunk (if (dex-if-eq (dex-aget info 2) (dex-sget "~Image;" "PNG" "I"))
                                 (java-static "ninePatchChunk" data offset length)
                                 0)))
                    (when (dex-if-nez opts)
                      (progn
                        (dex-iput opts "~BitmapFactory$Options;" "outWidth" "I" (dex-aget info 0))
                        (dex-iput opts "~BitmapFactory$Options;" "outHeight" "I" (dex-aget info 1))
                        (dex-iput-object opts "~BitmapFactory$Options;" "outMimeType" "~String;"
                          (dex-invoke-static "~Image;" "mimeType" "(I)~String;" (dex-aget info 2)))
                        (dex-iput-object opts "~BitmapFactory$Options;" "outConfig" "~Bitmap$Config;" config)
                        (dex-iput-object opts "~BitmapFactory$Options;" "outColorSpace" "~ColorSpace;"
                          (dex-invoke-static "~ColorSpace;" "get" "(~ColorSpace$Named;)~ColorSpace;"
                            (dex-sget-object "~ColorSpace$Named;" "SRGB" "~ColorSpace$Named;")))))
                    (when (and
                            (dex-if-nez chunk)
                            (dex-if-nez (dex-cmpl-float scale (dex-const-float #x3F800000))))
                      (java-static "scaleNinePatch" chunk scale (dex-aget info 0) (dex-aget info 1)))
                    (when (and (dex-if-nez out-padding) (dex-if-nez chunk))
                      (dex-invoke-virtual out-padding "~Rect;" "set" "(IIII)V"
                        (java-static "chunk32" chunk 12) (java-static "chunk32" chunk 20)
                        (java-static "chunk32" chunk 16) (java-static "chunk32" chunk 24)))
                    (when (or (dex-if-nez bounds-only) (dex-if-eqz pixels)) (java-return 0))
                    (let ((w (dex-aget info 0)))
                      (let ((h (dex-aget info 1)))
                        (when (dex-if-eq config (dex-sget-object "~Bitmap$Config;" "ALPHA_8" "~Bitmap$Config;"))
                          (let* ((i 0))
                            (java-loop ((dex-if-lt i (dex-array-length pixels)) (setq i (dex-add-int i 1)))
                              (let* ((%array-4 pixels) (%index-5 i))
                                (dex-aput %array-4 %index-5
                                  (dex-and-int (dex-aget %array-4 %index-5) -16777216))))))
                        (let ((b 0))
                          (if (and
                                (and
                                  (dex-if-nez reuse)
                                  (dex-if-nez (dex-invoke-virtual reuse "~Bitmap;" "isMutable" "()Z")))
                                (not (dex-if-nez (dex-invoke-virtual reuse "~Bitmap;" "isRecycled" "()Z"))))
                            (progn
                              (setq b reuse)
                              (dex-invoke-virtual b "~Bitmap;" "reconfigure" "(II~Bitmap$Config;)V" w h config)
                              (dex-invoke-virtual b "~Bitmap;" "setPixels" "([IIIIIII)V" pixels 0 w 0 0 w h))
                            (setq b (dex-invoke-static "~Bitmap;" "ofPixels" "([III~Bitmap$Config;Z)~Bitmap;"
                                      pixels w h config (b2i (and
                                                               (dex-if-nez opts)
                                                               (dex-if-nez (dex-iget-boolean opts
                                                                             "~BitmapFactory$Options;"
                                                                             "inMutable" "Z")))))))
                          (dex-invoke-virtual b "~Bitmap;" "setHasAlpha" "(Z)V"
                            (b2i (or
                                   (dex-if-nez (dex-aget info 3))
                                   (dex-if-eq config (dex-sget-object "~Bitmap$Config;" "ALPHA_8"
                                                       "~Bitmap$Config;")))))
                          (dex-iput-object b "~Bitmap;" "ninePatchChunk" "[B" chunk)
                          (when (and
                                  (dex-if-nez opts)
                                  (dex-if-nez (dex-iget opts "~BitmapFactory$Options;" "inDensity" "I")))
                            (dex-invoke-virtual b "~Bitmap;" "setDensity" "(I)V"
                              (if (dex-if-nez (dex-cmpl-float scale (dex-const-float #x3F800000)))
                                (dex-iget opts "~BitmapFactory$Options;" "inTargetDensity" "I")
                                (dex-iget opts "~BitmapFactory$Options;" "inDensity" "I"))))
                          (java-return b)))))))))))))
  (:method "ninePatchChunk" "([BII)[B" (data offset length) (:private :static)
    (let ((end (dex-add-int offset length)))
      (let* ((at (dex-add-int offset 8)))
        (java-loop ((dex-if-ge (dex-sub-int end at) 12))
          (let ((size (java-static "be32" data at)))
            (when (or (dex-if-ltz size) (dex-if-lt (dex-sub-int (dex-sub-int end at) 12) size))
              (java-return 0))
            (let ((type (java-static "be32" data (dex-add-int at 4))))
              (when (dex-if-eq type 1852855395)
                (progn
                  (when (dex-if-lt size 32) (java-return 0))
                  (let ((nx (dex-and-int (dex-aget-byte data (dex-add-int at 9)) 255)))
                    (let ((ny (dex-and-int (dex-aget-byte data (dex-add-int at 10)) 255)))
                      (let ((nc (dex-and-int (dex-aget-byte data (dex-add-int at 11)) 255)))
                        (when (dex-if-lt size (dex-add-int 32 (dex-mul-int 4 (dex-add-int (dex-add-int nx ny)
                                                                               nc))))
                          (java-return 0))
                        (let ((chunk (dex-new-array "[B" size)))
                          (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" data
                            (dex-add-int at 8) chunk 0 size)
                          (let* ((i 4))
                            (java-loop ((dex-if-le (dex-add-int i 4)
                                          (dex-add-int 32 (dex-mul-int 4 (dex-add-int (dex-add-int nx ny) nc))))
                                        (setq i (dex-add-int i 4)))
                              (let ((b0 (dex-aget-byte chunk i)))
                                (let ((b1 (dex-aget-byte chunk (dex-add-int i 1))))
                                  (let* ((%array-5 chunk) (%index-6 i))
                                    (dex-aput-byte %array-5 %index-6 (dex-aget-byte chunk (dex-add-int i 3))))
                                  (let* ((%array-7 chunk) (%index-8 (dex-add-int i 1)))
                                    (dex-aput-byte %array-7 %index-8 (dex-aget-byte chunk (dex-add-int i 2))))
                                  (let* ((%array-9 chunk) (%index-10 (dex-add-int i 2)))
                                    (dex-aput-byte %array-9 %index-10 b1))
                                  (let* ((%array-11 chunk) (%index-12 (dex-add-int i 3)))
                                    (dex-aput-byte %array-11 %index-12 b0))))))
                          (java-return chunk)))))))
              (when (or (dex-if-eq type 1229209940) (dex-if-eq type 1229278788)) (java-return 0))
              (setq at (dex-add-int at (dex-add-int 12 size)))))))
      (java-return 0)))
  (:method "be32" "([BI)I" (b at) (:private :static)
    (java-return (dex-or-int
                   (dex-or-int
                     (dex-or-int (dex-shl-int (dex-and-int (dex-aget-byte b at) 255) 24)
                       (dex-shl-int (dex-and-int (dex-aget-byte b (dex-add-int at 1)) 255) 16))
                     (dex-shl-int (dex-and-int (dex-aget-byte b (dex-add-int at 2)) 255) 8))
                   (dex-and-int (dex-aget-byte b (dex-add-int at 3)) 255))))
  (:method "chunk32" "([BI)I" (c at) (:static)
    (java-return (dex-or-int
                   (dex-or-int
                     (dex-or-int (dex-and-int (dex-aget-byte c at) 255)
                       (dex-shl-int (dex-and-int (dex-aget-byte c (dex-add-int at 1)) 255) 8))
                     (dex-shl-int (dex-and-int (dex-aget-byte c (dex-add-int at 2)) 255) 16))
                   (dex-shl-int (dex-and-int (dex-aget-byte c (dex-add-int at 3)) 255) 24))))
  (:method "putChunk32" "([BII)V" (c at v) (:private :static)
    (let* ((%array-1 c) (%index-2 at)) (dex-aput-byte %array-1 %index-2 (dex-int-to-byte v)))
    (let* ((%array-3 c) (%index-4 (dex-add-int at 1)))
      (dex-aput-byte %array-3 %index-4 (dex-int-to-byte (dex-shr-int v 8))))
    (let* ((%array-5 c) (%index-6 (dex-add-int at 2)))
      (dex-aput-byte %array-5 %index-6 (dex-int-to-byte (dex-shr-int v 16))))
    (let* ((%array-7 c) (%index-8 (dex-add-int at 3)))
      (dex-aput-byte %array-7 %index-8 (dex-int-to-byte (dex-shr-int v 24)))))
  (:method "scaleNinePatch" "([BFII)V" (chunk scale width height) (:private :static)
    (let* ((at 12))
      (java-loop ((dex-if-lt at 28) (setq at (dex-add-int at 4)))
        (java-static "putChunk32" chunk at
          (dex-float-to-int (dex-add-float
                              (dex-mul-float (dex-int-to-float (java-static "chunk32" chunk at)) scale)
                              (dex-const-float #x3F000000))))))
    (let ((nx (dex-and-int (dex-aget-byte chunk 1) 255)))
      (let ((ny (dex-and-int (dex-aget-byte chunk 2) 255)))
        (java-static "scaleDivs" chunk 32 nx scale width)
        (java-static "scaleDivs" chunk (dex-add-int 32 (dex-mul-int 4 nx)) ny scale height))))
  (:method "scaleDivs" "([BIIFI)V" (chunk at count scale max) (:private :static)
    (let ((highest 0))
      (let* ((i 0))
        (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
          (let ((div (dex-float-to-int (dex-add-float
                                         (dex-mul-float
                                           (dex-int-to-float (java-static "chunk32" chunk
                                                               (dex-add-int at (dex-mul-int 4 i)))) scale)
                                         (dex-const-float #x3F000000)))))
            (when (and (dex-if-gtz i) (dex-if-le div highest)) (setq div (dex-add-int highest 1)))
            (setq highest (dex-invoke-static "~Math;" "min" "(II)I" div max))
            (java-static "putChunk32" chunk (dex-add-int at (dex-mul-int 4 i)) highest)))))))
(java-class "~BitmapFactory$Options;"
  (:super "~Object;" :access (:public :static) :source t :outer "~BitmapFactory;")
  (:field "inBitmap" "~Bitmap;" (:public))
  (:fields "Z" (:public) "inMutable" "inJustDecodeBounds")
  (:field "inSampleSize" "I" (:public))
  (:field "inPreferredConfig" "~Bitmap$Config;" (:public))
  (:field "inPreferredColorSpace" "~ColorSpace;" (:public))
  (:fields "Z" (:public) "inPremultiplied" "inDither")
  (:fields "I" (:public) "inDensity" "inTargetDensity" "inScreenDensity")
  (:fields "Z" (:public) "inScaled" "inPurgeable" "inInputShareable" "inPreferQualityOverSpeed")
  (:fields "I" (:public) "outWidth" "outHeight")
  (:field "outMimeType" "~String;" (:public))
  (:field "outConfig" "~Bitmap$Config;" (:public))
  (:field "outColorSpace" "~ColorSpace;" (:public))
  (:field "inTempStorage" "[B" (:public))
  (:field "mCancel" "Z" (:public))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "inPreferredConfig" (dex-sget-object "~Bitmap$Config;" "ARGB_8888" "~Bitmap$Config;"))
    (java-set-field "inPremultiplied" 1)
    (java-set-field "inScaled" 1))
  (:method "requestCancelDecode" "()V" () (:public)))
(java-class "~BitmapShader;"
  (:super "~Shader;" :access (:public) :source t)
  (:method "<init>" "(~Bitmap;~Shader$TileMode;~Shader$TileMode;)V" (bitmap tile-x tile-y)
      (:public :constructor)
    (dex-invoke-direct this "~Shader;" "<init>" "()V")
    (dex-iput this "~Shader;" "kind" "I" 4)
    (dex-iput-object this "~Shader;" "bitmap" "~Bitmap;" bitmap)
    (dex-iput-object this "~Shader;" "tile" "~Shader$TileMode;" tile-x)
    (dex-iput-object this "~Shader;" "tileY" "~Shader$TileMode;" tile-y)))
(java-class "~BlendMode;"
  (:super "~Enum;" :access (:public :final :enum) :source t)
  (:enums "CLEAR" "SRC" "DST" "SRC_OVER" "DST_OVER" "SRC_IN" "DST_IN" "SRC_OUT" "DST_OUT" "SRC_ATOP"
    "DST_ATOP" "XOR" "PLUS" "MODULATE" "SCREEN" "OVERLAY" "DARKEN" "LIGHTEN" "COLOR_DODGE" "COLOR_BURN"
    "HARD_LIGHT" "SOFT_LIGHT" "DIFFERENCE" "EXCLUSION" "MULTIPLY" "HUE" "SATURATION" "COLOR" "LUMINOSITY")
  (:field "skia" "I" (:final))
  (:field "$VALUES" "[~BlendMode;" (:private :static :final :synthetic))
  (:method "<init>" "(~String;II)V" (%name %ordinal skia) (:private :constructor)
    (dex-invoke-direct this "~Enum;" "<init>" "(~String;I)V" %name %ordinal)
    (java-set-field "skia" skia))
  (:get "skia" "skia")
  (:method "fromPorterDuff" "(~PorterDuff$Mode;)~BlendMode;" (m) (:static)
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual m "~PorterDuff$Mode;" "ordinal" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) ((3) case-6) ((4) case-7)
            ((5) case-8) ((6) case-9) ((7) case-10) ((8) case-11) ((9) case-12) ((10) case-13) ((11) case-14)
            ((12) case-15) ((13) case-16) ((14) case-17) ((15) case-18) ((16) case-19) ((17) case-20)
            (:default case-21))
          case-3
          (java-return (dex-sget-object :self "CLEAR" :self))
          case-4
          (java-return (dex-sget-object :self "SRC" :self))
          case-5
          (java-return (dex-sget-object :self "DST" :self))
          case-6
          (java-return (dex-sget-object :self "SRC_OVER" :self))
          case-7
          (java-return (dex-sget-object :self "DST_OVER" :self))
          case-8
          (java-return (dex-sget-object :self "SRC_IN" :self))
          case-9
          (java-return (dex-sget-object :self "DST_IN" :self))
          case-10
          (java-return (dex-sget-object :self "SRC_OUT" :self))
          case-11
          (java-return (dex-sget-object :self "DST_OUT" :self))
          case-12
          (java-return (dex-sget-object :self "SRC_ATOP" :self))
          case-13
          (java-return (dex-sget-object :self "DST_ATOP" :self))
          case-14
          (java-return (dex-sget-object :self "XOR" :self))
          case-15
          (java-return (dex-sget-object :self "DARKEN" :self))
          case-16
          (java-return (dex-sget-object :self "LIGHTEN" :self))
          case-17
          (java-return (dex-sget-object :self "MODULATE" :self))
          case-18
          (java-return (dex-sget-object :self "SCREEN" :self))
          case-19
          (java-return (dex-sget-object :self "PLUS" :self))
          case-20
          (java-return (dex-sget-object :self "OVERLAY" :self))
          case-21
          (java-return (dex-sget-object :self "SRC_OVER" :self))))))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "CLEAR" :self (java-new :self "(~String;II)V" (dex-const-string "CLEAR") 0 0))
    (dex-sput-object :self "SRC" :self (java-new :self "(~String;II)V" (dex-const-string "SRC") 1 1))
    (dex-sput-object :self "DST" :self (java-new :self "(~String;II)V" (dex-const-string "DST") 2 2))
    (dex-sput-object :self "SRC_OVER" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_OVER") 3 3))
    (dex-sput-object :self "DST_OVER" :self (java-new :self "(~String;II)V" (dex-const-string "DST_OVER") 4 4))
    (dex-sput-object :self "SRC_IN" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_IN") 5 5))
    (dex-sput-object :self "DST_IN" :self (java-new :self "(~String;II)V" (dex-const-string "DST_IN") 6 6))
    (dex-sput-object :self "SRC_OUT" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_OUT") 7 7))
    (dex-sput-object :self "DST_OUT" :self (java-new :self "(~String;II)V" (dex-const-string "DST_OUT") 8 8))
    (dex-sput-object :self "SRC_ATOP" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_ATOP") 9 9))
    (dex-sput-object :self "DST_ATOP"
      :self (java-new :self "(~String;II)V" (dex-const-string "DST_ATOP") 10 10))
    (dex-sput-object :self "XOR" :self (java-new :self "(~String;II)V" (dex-const-string "XOR") 11 11))
    (dex-sput-object :self "PLUS" :self (java-new :self "(~String;II)V" (dex-const-string "PLUS") 12 12))
    (dex-sput-object :self "MODULATE"
      :self (java-new :self "(~String;II)V" (dex-const-string "MODULATE") 13 13))
    (dex-sput-object :self "SCREEN" :self (java-new :self "(~String;II)V" (dex-const-string "SCREEN") 14 14))
    (dex-sput-object :self "OVERLAY" :self (java-new :self "(~String;II)V" (dex-const-string "OVERLAY") 15 15))
    (dex-sput-object :self "DARKEN" :self (java-new :self "(~String;II)V" (dex-const-string "DARKEN") 16 16))
    (dex-sput-object :self "LIGHTEN" :self (java-new :self "(~String;II)V" (dex-const-string "LIGHTEN") 17 17))
    (dex-sput-object :self "COLOR_DODGE"
      :self (java-new :self "(~String;II)V" (dex-const-string "COLOR_DODGE") 18 18))
    (dex-sput-object :self "COLOR_BURN"
      :self (java-new :self "(~String;II)V" (dex-const-string "COLOR_BURN") 19 19))
    (dex-sput-object :self "HARD_LIGHT"
      :self (java-new :self "(~String;II)V" (dex-const-string "HARD_LIGHT") 20 20))
    (dex-sput-object :self "SOFT_LIGHT"
      :self (java-new :self "(~String;II)V" (dex-const-string "SOFT_LIGHT") 21 21))
    (dex-sput-object :self "DIFFERENCE"
      :self (java-new :self "(~String;II)V" (dex-const-string "DIFFERENCE") 22 22))
    (dex-sput-object :self "EXCLUSION"
      :self (java-new :self "(~String;II)V" (dex-const-string "EXCLUSION") 23 23))
    (dex-sput-object :self "MULTIPLY"
      :self (java-new :self "(~String;II)V" (dex-const-string "MULTIPLY") 24 24))
    (dex-sput-object :self "HUE" :self (java-new :self "(~String;II)V" (dex-const-string "HUE") 25 25))
    (dex-sput-object :self "SATURATION"
      :self (java-new :self "(~String;II)V" (dex-const-string "SATURATION") 26 26))
    (dex-sput-object :self "COLOR" :self (java-new :self "(~String;II)V" (dex-const-string "COLOR") 27 27))
    (dex-sput-object :self "LUMINOSITY"
      :self (java-new :self "(~String;II)V" (dex-const-string "LUMINOSITY") 28 28))
    (let ((%values (dex-new-array "[~BlendMode;" 29)))
      (dex-aput-object %values 0 (dex-sget-object :self "CLEAR" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "SRC" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "DST" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "SRC_OVER" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "DST_OVER" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "SRC_IN" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "DST_IN" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "SRC_OUT" :self))
      (dex-aput-object %values 8 (dex-sget-object :self "DST_OUT" :self))
      (dex-aput-object %values 9 (dex-sget-object :self "SRC_ATOP" :self))
      (dex-aput-object %values 10 (dex-sget-object :self "DST_ATOP" :self))
      (dex-aput-object %values 11 (dex-sget-object :self "XOR" :self))
      (dex-aput-object %values 12 (dex-sget-object :self "PLUS" :self))
      (dex-aput-object %values 13 (dex-sget-object :self "MODULATE" :self))
      (dex-aput-object %values 14 (dex-sget-object :self "SCREEN" :self))
      (dex-aput-object %values 15 (dex-sget-object :self "OVERLAY" :self))
      (dex-aput-object %values 16 (dex-sget-object :self "DARKEN" :self))
      (dex-aput-object %values 17 (dex-sget-object :self "LIGHTEN" :self))
      (dex-aput-object %values 18 (dex-sget-object :self "COLOR_DODGE" :self))
      (dex-aput-object %values 19 (dex-sget-object :self "COLOR_BURN" :self))
      (dex-aput-object %values 20 (dex-sget-object :self "HARD_LIGHT" :self))
      (dex-aput-object %values 21 (dex-sget-object :self "SOFT_LIGHT" :self))
      (dex-aput-object %values 22 (dex-sget-object :self "DIFFERENCE" :self))
      (dex-aput-object %values 23 (dex-sget-object :self "EXCLUSION" :self))
      (dex-aput-object %values 24 (dex-sget-object :self "MULTIPLY" :self))
      (dex-aput-object %values 25 (dex-sget-object :self "HUE" :self))
      (dex-aput-object %values 26 (dex-sget-object :self "SATURATION" :self))
      (dex-aput-object %values 27 (dex-sget-object :self "COLOR" :self))
      (dex-aput-object %values 28 (dex-sget-object :self "LUMINOSITY" :self))
      (java-sput "$VALUES" %values))))
(java-class "Landroid/graphics/BlendModeColorFilter;"
  (:super "~ColorFilter;" :access (:public :final) :source t)
  (:method "<init>" "(I~BlendMode;)V" (color mode) (:public :constructor)
    (dex-invoke-direct this "~ColorFilter;" "<init>" "()V")
    (dex-iput this "~ColorFilter;" "kind" "I" 1)
    (dex-iput this "~ColorFilter;" "color" "I" color)
    (dex-iput-object this "~ColorFilter;" "mode" "~BlendMode;" mode))
  (:method "getColor" "()I" () (:public) (java-return (dex-iget this "~ColorFilter;" "color" "I")))
  (:method "getMode" "()~BlendMode;" () (:public)
    (java-return (dex-iget-object this "~ColorFilter;" "mode" "~BlendMode;")))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((f 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance f :self o)
                              (dex-if-eq (dex-iget f "~ColorFilter;" "color" "I")
                                (dex-iget this "~ColorFilter;" "color" "I")))
                            (dex-if-eq (dex-iget-object f "~ColorFilter;" "mode" "~BlendMode;")
                              (dex-iget-object this "~ColorFilter;" "mode" "~BlendMode;"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int 31 (dex-invoke-virtual
                                     (dex-iget-object this "~ColorFilter;" "mode" "~BlendMode;") "~BlendMode;"
                                     "hashCode" "()I")) (dex-iget this "~ColorFilter;" "color" "I")))))
(java-class "~BlurMaskFilter;"
  (:super "~MaskFilter;" :access (:public) :source t)
  (:method "<init>" "(F~BlurMaskFilter$Blur;)V" (radius style) (:public :constructor)
    (dex-invoke-direct this "~MaskFilter;" "<init>" "()V")))
(java-class "~BlurMaskFilter$Blur;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~BlurMaskFilter;")
  (:enums "NORMAL" "SOLID" "OUTER" "INNER")
  (:field "$VALUES" "[~BlurMaskFilter$Blur;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NORMAL" :self (java-new :self "(~String;I)V" (dex-const-string "NORMAL") 0))
    (dex-sput-object :self "SOLID" :self (java-new :self "(~String;I)V" (dex-const-string "SOLID") 1))
    (dex-sput-object :self "OUTER" :self (java-new :self "(~String;I)V" (dex-const-string "OUTER") 2))
    (dex-sput-object :self "INNER" :self (java-new :self "(~String;I)V" (dex-const-string "INNER") 3))
    (let ((%values (dex-new-array "[~BlurMaskFilter$Blur;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "NORMAL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "SOLID" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "OUTER" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "INNER" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Canvas;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("ALL_SAVE_FLAG" 31) ("MATRIX_SAVE_FLAG" 1) ("CLIP_SAVE_FLAG" 2))
  (:field "list" "~DisplayList;")
  (:field "w" "~DisplayList$Writer;")
  (:field "bitmap" "~Bitmap;" (:private))
  (:field "width" "I")
  (:field "height" "I")
  (:field "density" "I" (:private))
  (:field "drawFilter" "~DrawFilter;" (:private))
  (:field "states" "~ArrayList;" (:private :final))
  (:field "matrix" "~Matrix;" (:private :final))
  (:field "clip" "~RectF;" (:private :final))
  (:field "DEFAULT_BITMAP_PAINT" "~Paint;" (:private :static :final))
  (:field "WARNED" "~Set;" (:private :static :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "states" (java-new "~ArrayList;" "()V"))
    (java-set-field "matrix" (java-new "~Matrix;" "()V"))
    (java-set-field "clip" (java-new "~RectF;" "()V"))
    (java-set-field "list" (java-new "~DisplayList;" "()V"))
    (java-set-field "w" (dex-invoke-virtual (java-field "list") "~DisplayList;" "writer"
                          "()~DisplayList$Writer;"))
    (dex-invoke-virtual (java-field "clip") "~RectF;" "set" "(FFFF)V"
      (dex-neg-float (dex-const-float #x4E6E6B28)) (dex-neg-float (dex-const-float #x4E6E6B28))
      (dex-const-float #x4E6E6B28) (dex-const-float #x4E6E6B28)))
  (:method "<init>" "(~Bitmap;)V" (bitmap) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "()V")
    (java-self "setBitmap" this bitmap))
  (:method "<init>" "(~DisplayList;II)V" (list width height) (:protected :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "states" (java-new "~ArrayList;" "()V"))
    (java-set-field "matrix" (java-new "~Matrix;" "()V"))
    (java-set-field "clip" (java-new "~RectF;" "()V"))
    (java-set-field "list" list)
    (java-set-field "w" (dex-invoke-virtual list "~DisplayList;" "writer" "()~DisplayList$Writer;"))
    (java-self "begin" this width height))
  (:method "begin" "(II)V" (width height) ()
    (java-set-field "width" width)
    (java-set-field "height" height)
    (dex-invoke-virtual (java-field "states") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "reset" "()V")
    (dex-invoke-virtual (java-field "clip") "~RectF;" "set" "(FFFF)V" (dex-int-to-float 0)
      (dex-int-to-float 0) (dex-int-to-float width) (dex-int-to-float height)))
  (:method "setBitmap" "(~Bitmap;)V" (bitmap) (:public)
    (java-set-field "bitmap" bitmap)
    (when (dex-if-nez bitmap)
      (progn
        (java-set-field "list" (dex-invoke-virtual bitmap "~Bitmap;" "drawing" "()~DisplayList;"))
        (java-set-field "w" (dex-invoke-virtual (java-field "list") "~DisplayList;" "writer"
                              "()~DisplayList$Writer;"))
        (java-self "begin" this (dex-invoke-virtual bitmap "~Bitmap;" "getWidth" "()I")
          (dex-invoke-virtual bitmap "~Bitmap;" "getHeight" "()I")))))
  (:method "isHardwareAccelerated" "()Z" () (:public) (java-return (b2i (dex-if-eqz (java-field "bitmap")))))
  (:method "isOpaque" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "bitmap"))
                        (not (dex-if-nez (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "hasAlpha" "()Z")))))))
  (:get "getWidth" "width")
  (:get "getHeight" "height")
  (:get "getDensity" "density")
  (:set "setDensity" "density" density)
  (:method "getMaximumBitmapWidth" "()I" () (:public) (java-return 16384))
  (:method "getMaximumBitmapHeight" "()I" () (:public) (java-return 16384))
  (:method "enableZ" "()V" () (:public))
  (:method "disableZ" "()V" () (:public))
  (:get "getDrawFilter" "drawFilter")
  (:set "setDrawFilter" "drawFilter" filter)
  (:method "push" "()V" () (:private)
    (let ((s (dex-new-array "[F" 13)))
      (dex-invoke-virtual (java-field "matrix") "~Matrix;" "getValues" "([F)V" s)
      (let* ((%array-1 s) (%index-2 9))
        (dex-aput %array-1 %index-2 (dex-iget (java-field "clip") "~RectF;" "left" "F")))
      (let* ((%array-3 s) (%index-4 10))
        (dex-aput %array-3 %index-4 (dex-iget (java-field "clip") "~RectF;" "top" "F")))
      (let* ((%array-5 s) (%index-6 11))
        (dex-aput %array-5 %index-6 (dex-iget (java-field "clip") "~RectF;" "right" "F")))
      (let* ((%array-7 s) (%index-8 12))
        (dex-aput %array-7 %index-8 (dex-iget (java-field "clip") "~RectF;" "bottom" "F")))
      (dex-invoke-virtual (java-field "states") "~ArrayList;" "add" "(~Object;)Z" s)))
  (:method "save" "()I" () (:public)
    (java-self "push" this)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "SAVE" "B"))
    (java-return (dex-invoke-virtual (java-field "states") "~ArrayList;" "size" "()I")))
  (:method "save" "(I)I" (save-flags) (:public) (java-return (dex-invoke-virtual this :self "save" "()I")))
  (:method "saveLayer" "(FFFF~Paint;)I" (left top right bottom paint) (:public)
    (java-self "push" this)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "SAVE_LAYER" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" left)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" top)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" right)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" bottom)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V"
      (if (dex-if-nez paint) (dex-invoke-virtual paint "~Paint;" "getAlpha" "()I") 255))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (if (and
            (dex-if-nez paint)
            (dex-if-nez (dex-invoke-virtual paint "~Paint;" "getBlendMode" "()~BlendMode;")))
        (dex-invoke-virtual (dex-invoke-virtual paint "~Paint;" "getBlendMode" "()~BlendMode;") "~BlendMode;"
          "skia" "()I")
        (dex-invoke-virtual (dex-sget-object "~BlendMode;" "SRC_OVER" "~BlendMode;") "~BlendMode;" "skia"
          "()I")))
    (java-return (dex-invoke-virtual (java-field "states") "~ArrayList;" "size" "()I")))
  (:method "saveLayer" "(FFFF~Paint;I)I" (l t% r b paint save-flags) (:public)
    (java-return (dex-invoke-virtual this :self "saveLayer" "(FFFF~Paint;)I" l t% r b paint)))
  (:method "saveLayer" "(~RectF;~Paint;)I" (bounds paint) (:public)
    (java-return (if (dex-if-nez bounds)
                   (dex-invoke-virtual this :self "saveLayer" "(FFFF~Paint;)I"
                     (dex-iget bounds "~RectF;" "left" "F") (dex-iget bounds "~RectF;" "top" "F")
                     (dex-iget bounds "~RectF;" "right" "F") (dex-iget bounds "~RectF;" "bottom" "F") paint)
                   (dex-invoke-virtual this :self "saveLayer" "(FFFF~Paint;)I" (dex-int-to-float 0)
                     (dex-int-to-float 0) (dex-int-to-float (java-field "width"))
                     (dex-int-to-float (java-field "height")) paint))))
  (:method "saveLayer" "(~RectF;~Paint;I)I" (bounds paint save-flags) (:public)
    (java-return (dex-invoke-virtual this :self "saveLayer" "(~RectF;~Paint;)I" bounds paint)))
  (:method "saveLayerAlpha" "(FFFFI)I" (l t% r b alpha) (:public)
    (let ((p (java-new "~Paint;" "()V")))
      (dex-invoke-virtual p "~Paint;" "setAlpha" "(I)V"
        (dex-invoke-static "~Math;" "min" "(II)I" 255 (dex-invoke-static "~Math;" "max" "(II)I" 0 alpha)))
      (java-return (dex-invoke-virtual this :self "saveLayer" "(FFFF~Paint;)I" l t% r b p))))
  (:method "saveLayerAlpha" "(FFFFII)I" (l t% r b alpha save-flags) (:public)
    (java-return (dex-invoke-virtual this :self "saveLayerAlpha" "(FFFFI)I" l t% r b alpha)))
  (:method "saveLayerAlpha" "(~RectF;I)I" (bounds alpha) (:public)
    (java-return (if (dex-if-nez bounds)
                   (dex-invoke-virtual this :self "saveLayerAlpha" "(FFFFI)I"
                     (dex-iget bounds "~RectF;" "left" "F") (dex-iget bounds "~RectF;" "top" "F")
                     (dex-iget bounds "~RectF;" "right" "F") (dex-iget bounds "~RectF;" "bottom" "F") alpha)
                   (dex-invoke-virtual this :self "saveLayerAlpha" "(FFFFI)I" (dex-int-to-float 0)
                     (dex-int-to-float 0) (dex-int-to-float (java-field "width"))
                     (dex-int-to-float (java-field "height")) alpha))))
  (:method "saveLayerAlpha" "(~RectF;II)I" (bounds alpha save-flags) (:public)
    (java-return (dex-invoke-virtual this :self "saveLayerAlpha" "(~RectF;I)I" bounds alpha)))
  (:method "restore" "()V" () (:public)
    (when (dex-if-nez (dex-invoke-virtual (java-field "states") "~ArrayList;" "isEmpty" "()Z"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Underflow in restore - more restores than saves"))))
    (let ((s (dex-check-cast "[F" (dex-invoke-virtual (java-field "states") "~ArrayList;" "remove"
                                    "(I)~Object;" (dex-sub-int
                                                    (dex-invoke-virtual (java-field "states") "~ArrayList;"
                                                      "size" "()I") 1)))))
      (dex-invoke-virtual (java-field "matrix") "~Matrix;" "setValues" "([F)V"
        (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" s 9))
      (dex-invoke-virtual (java-field "clip") "~RectF;" "set" "(FFFF)V" (dex-aget s 9) (dex-aget s 10)
        (dex-aget s 11) (dex-aget s 12))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
        (dex-sget-byte "~DisplayList;" "RESTORE" "B"))))
  (:method "getSaveCount" "()I" () (:public)
    (java-return (dex-add-int (dex-invoke-virtual (java-field "states") "~ArrayList;" "size" "()I") 1)))
  (:method "restoreToCount" "(I)V" (save-count) (:public)
    (when (dex-if-lt save-count 1)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Underflow in restoreToCount - more restores than saves"))))
    (java-loop ((dex-if-gt
                  (dex-add-int (dex-invoke-virtual (java-field "states") "~ArrayList;" "size" "()I") 1)
                  save-count))
      (java-self "restore" this)))
  (:method "translate" "(FF)V" (dx dy) (:public)
    (when (and
            (dex-if-eqz (dex-cmpl-float dx (dex-int-to-float 0)))
            (dex-if-eqz (dex-cmpl-float dy (dex-int-to-float 0))))
      (java-return))
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "preTranslate" "(FF)Z" dx dy)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "TRANSLATE" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" dx)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" dy))
  (:method "scale" "(FF)V" (sx sy) (:public)
    (when (and
            (dex-if-eqz (dex-cmpl-float sx (dex-int-to-float 1)))
            (dex-if-eqz (dex-cmpl-float sy (dex-int-to-float 1))))
      (java-return))
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "preScale" "(FF)Z" sx sy)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "SCALE" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" sx)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" sy))
  (:method "scale" "(FFFF)V" (sx sy px py) (:public :final)
    (when (and
            (dex-if-eqz (dex-cmpl-float sx (dex-int-to-float 1)))
            (dex-if-eqz (dex-cmpl-float sy (dex-int-to-float 1))))
      (java-return))
    (java-self "translate" this px py)
    (dex-invoke-virtual this :self "scale" "(FF)V" sx sy)
    (java-self "translate" this (dex-neg-float px) (dex-neg-float py)))
  (:method "rotate" "(F)V" (degrees) (:public)
    (when (dex-if-eqz (dex-cmpl-float degrees (dex-int-to-float 0))) (java-return))
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "preRotate" "(F)Z" degrees)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "ROTATE" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" degrees))
  (:method "rotate" "(FFF)V" (degrees px py) (:public :final)
    (when (dex-if-eqz (dex-cmpl-float degrees (dex-int-to-float 0))) (java-return))
    (java-self "translate" this px py)
    (dex-invoke-virtual this :self "rotate" "(F)V" degrees)
    (java-self "translate" this (dex-neg-float px) (dex-neg-float py)))
  (:method "skew" "(FF)V" (sx sy) (:public)
    (let ((m (java-new "~Matrix;" "()V")))
      (dex-invoke-virtual m "~Matrix;" "setSkew" "(FF)V" sx sy)
      (java-self "concat" this m)))
  (:method "concat" "(~Matrix;)V" (m) (:public)
    (when (or (dex-if-eqz m) (dex-if-nez (dex-invoke-virtual m "~Matrix;" "isIdentity" "()Z"))) (java-return))
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "preConcat" "(~Matrix;)Z" m)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "CONCAT" "B"))
    (java-for-each (v "[F" (dex-invoke-virtual m "~Matrix;" "values" "()[F"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" v)))
  (:method "setMatrix" "(~Matrix;)V" (m) (:public)
    (dex-invoke-virtual (java-field "matrix") "~Matrix;" "set" "(~Matrix;)V" m)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "SET_MATRIX" "B"))
    (java-for-each (v "[F" (dex-invoke-virtual (if (dex-if-nez m) m (java-new "~Matrix;" "()V")) "~Matrix;"
                             "values" "()[F"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" v)))
  (:method "getMatrix" "(~Matrix;)V" (ctm) (:public)
    (dex-invoke-virtual ctm "~Matrix;" "set" "(~Matrix;)V" (java-field "matrix")))
  (:method "getMatrix" "()~Matrix;" () (:public :final)
    (java-return (java-new "~Matrix;" "(~Matrix;)V" (java-field "matrix"))))
  (:method "clipRect0" "(FFFFI)Z" (l t% r b op) (:private)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "CLIP_RECT" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" l)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" t%)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" r)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" b)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" op)
    (when (dex-if-eqz op)
      (let ((d (java-new "~RectF;" "(FFFF)V" l t% r b)))
        (dex-invoke-virtual (java-field "matrix") "~Matrix;" "mapRect" "(~RectF;)Z" d)
        (when (not (dex-if-nez (dex-invoke-virtual (java-field "clip") "~RectF;" "intersect" "(~RectF;)Z" d)))
          (dex-invoke-virtual (java-field "clip") "~RectF;" "set" "(FFFF)V" (dex-int-to-float 0)
            (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 0)))))
    (java-return (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "clip") "~RectF;" "isEmpty" "()Z"))))))
  (:method "clipRect" "(FFFF)Z" (left top right bottom) (:public)
    (java-return (java-self "clipRect0" this left top right bottom 0)))
  (:method "clipRect" "(IIII)Z" (left top right bottom) (:public)
    (java-return (java-self "clipRect0" this (dex-int-to-float left) (dex-int-to-float top)
                   (dex-int-to-float right) (dex-int-to-float bottom) 0)))
  (:method "clipRect" "(~Rect;)Z" (r) (:public)
    (java-return (java-self "clipRect0" this (dex-int-to-float (dex-iget r "~Rect;" "left" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "top" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "right" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "bottom" "I")) 0)))
  (:method "clipRect" "(~RectF;)Z" (r) (:public)
    (java-return (java-self "clipRect0" this (dex-iget r "~RectF;" "left" "F")
                   (dex-iget r "~RectF;" "top" "F") (dex-iget r "~RectF;" "right" "F")
                   (dex-iget r "~RectF;" "bottom" "F") 0)))
  (:method "clipRect" "(FFFF~Region$Op;)Z" (l t% r b op) (:public)
    (java-return (java-self "clipRect0" this l t% r b
                   (if (dex-if-eq op (dex-sget-object "~Region$Op;" "DIFFERENCE" "~Region$Op;")) 1 0))))
  (:method "clipRect" "(~Rect;~Region$Op;)Z" (r op) (:public)
    (java-return (dex-invoke-virtual this :self "clipRect" "(FFFF~Region$Op;)Z"
                   (dex-int-to-float (dex-iget r "~Rect;" "left" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "top" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "right" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "bottom" "I")) op)))
  (:method "clipRect" "(~RectF;~Region$Op;)Z" (r op) (:public)
    (java-return (dex-invoke-virtual this :self "clipRect" "(FFFF~Region$Op;)Z"
                   (dex-iget r "~RectF;" "left" "F") (dex-iget r "~RectF;" "top" "F")
                   (dex-iget r "~RectF;" "right" "F") (dex-iget r "~RectF;" "bottom" "F") op)))
  (:method "clipOutRect" "(FFFF)Z" (l t% r b) (:public) (java-return (java-self "clipRect0" this l t% r b 1)))
  (:method "clipOutRect" "(IIII)Z" (l t% r b) (:public)
    (java-return (java-self "clipRect0" this (dex-int-to-float l) (dex-int-to-float t%) (dex-int-to-float r)
                   (dex-int-to-float b) 1)))
  (:method "clipOutRect" "(~Rect;)Z" (r) (:public)
    (java-return (java-self "clipRect0" this (dex-int-to-float (dex-iget r "~Rect;" "left" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "top" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "right" "I"))
                   (dex-int-to-float (dex-iget r "~Rect;" "bottom" "I")) 1)))
  (:method "clipOutRect" "(~RectF;)Z" (r) (:public)
    (java-return (java-self "clipRect0" this (dex-iget r "~RectF;" "left" "F")
                   (dex-iget r "~RectF;" "top" "F") (dex-iget r "~RectF;" "right" "F")
                   (dex-iget r "~RectF;" "bottom" "F") 1)))
  (:method "clipPath0" "(~Path;I)Z" (path op) (:private)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "CLIP_PATH" "B"))
    (java-self "writePath" this path)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" op)
    (when (dex-if-eqz op)
      (let ((b (java-new "~RectF;" "()V")))
        (dex-invoke-virtual path "~Path;" "computeBounds" "(~RectF;Z)V" b 1)
        (dex-invoke-virtual (java-field "matrix") "~Matrix;" "mapRect" "(~RectF;)Z" b)
        (when (and
                (not (dex-if-nez (dex-invoke-virtual path "~Path;" "isInverseFillType" "()Z")))
                (not (dex-if-nez (dex-invoke-virtual (java-field "clip") "~RectF;" "intersect" "(~RectF;)Z" b))))
          (dex-invoke-virtual (java-field "clip") "~RectF;" "set" "(FFFF)V" (dex-int-to-float 0)
            (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 0)))))
    (java-return (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "clip") "~RectF;" "isEmpty" "()Z"))))))
  (:method "clipPath" "(~Path;)Z" (path) (:public) (java-return (java-self "clipPath0" this path 0)))
  (:method "clipPath" "(~Path;~Region$Op;)Z" (path op) (:public)
    (java-return (java-self "clipPath0" this path
                   (if (dex-if-eq op (dex-sget-object "~Region$Op;" "DIFFERENCE" "~Region$Op;")) 1 0))))
  (:method "clipOutPath" "(~Path;)Z" (path) (:public) (java-return (java-self "clipPath0" this path 1)))
  (:method "clipRegion" "(~Region;~Region$Op;)Z" (region op) (:public)
    (java-return (dex-invoke-virtual this :self "clipRect" "(~Rect;~Region$Op;)Z"
                   (dex-invoke-virtual region "~Region;" "getBounds" "()~Rect;") op)))
  (:method "clipRegion" "(~Region;)Z" (region) (:public)
    (java-return (dex-invoke-virtual this :self "clipRect" "(~Rect;)Z"
                   (dex-invoke-virtual region "~Region;" "getBounds" "()~Rect;"))))
  (:method "getClipBounds" "(~Rect;)Z" (bounds) (:public)
    (let ((inverse (java-new "~Matrix;" "()V")))
      (let ((r (java-new "~RectF;" "(~RectF;)V" (java-field "clip"))))
        (when (dex-if-nez (dex-invoke-virtual (java-field "matrix") "~Matrix;" "invert" "(~Matrix;)Z" inverse))
          (dex-invoke-virtual inverse "~Matrix;" "mapRect" "(~RectF;)Z" r))
        (dex-invoke-virtual r "~RectF;" "roundOut" "(~Rect;)V" bounds)
        (java-return (b2i (not (dex-if-nez (dex-invoke-virtual bounds "~Rect;" "isEmpty" "()Z"))))))))
  (:method "getClipBounds" "()~Rect;" () (:public :final)
    (let ((r (java-new "~Rect;" "()V")))
      (dex-invoke-virtual this :self "getClipBounds" "(~Rect;)Z" r)
      (java-return r)))
  (:method "quickReject" "(FFFF)Z" (left top right bottom) (:public)
    (let ((r (java-new "~RectF;" "(FFFF)V" left top right bottom)))
      (dex-invoke-virtual (java-field "matrix") "~Matrix;" "mapRect" "(~RectF;)Z" r)
      (java-return (b2i (or
                          (not (dex-if-nez (dex-invoke-static "~RectF;" "intersects" "(~RectF;~RectF;)Z" r
                                             (java-field "clip"))))
                          (and
                            (dex-if-nez (dex-invoke-virtual r "~RectF;" "isEmpty" "()Z"))
                            (or
                              (dex-if-ltz (dex-cmpg-float (dex-invoke-virtual r "~RectF;" "width" "()F")
                                            (dex-int-to-float 0)))
                              (dex-if-ltz (dex-cmpg-float (dex-invoke-virtual r "~RectF;" "height" "()F")
                                            (dex-int-to-float 0))))))))))
  (:method "quickReject" "(FFFF~Canvas$EdgeType;)Z" (l t% r b type) (:public)
    (java-return (dex-invoke-virtual this :self "quickReject" "(FFFF)Z" l t% r b)))
  (:method "quickReject" "(~RectF;)Z" (rect) (:public)
    (java-return (dex-invoke-virtual this :self "quickReject" "(FFFF)Z" (dex-iget rect "~RectF;" "left" "F")
                   (dex-iget rect "~RectF;" "top" "F") (dex-iget rect "~RectF;" "right" "F")
                   (dex-iget rect "~RectF;" "bottom" "F"))))
  (:method "quickReject" "(~RectF;~Canvas$EdgeType;)Z" (rect type) (:public)
    (java-return (dex-invoke-virtual this :self "quickReject" "(~RectF;)Z" rect)))
  (:method "quickReject" "(~Path;)Z" (path) (:public)
    (let ((b (java-new "~RectF;" "()V")))
      (dex-invoke-virtual path "~Path;" "computeBounds" "(~RectF;Z)V" b 0)
      (java-return (dex-invoke-virtual this :self "quickReject" "(~RectF;)Z" b))))
  (:method "quickReject" "(~Path;~Canvas$EdgeType;)Z" (path type) (:public)
    (java-return (dex-invoke-virtual this :self "quickReject" "(~Path;)Z" path)))
  (:method "writePath" "(~Path;)V" (p) ()
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-invoke-virtual (dex-invoke-virtual p "~Path;" "getFillType" "()~Path$FillType;") "~Path$FillType;"
        "ordinal" "()I"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V"
      (dex-iget p "~Path;" "verbCount" "I"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V"
      (dex-iget p "~Path;" "pointCount" "I"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "bytes" "([BII)V"
      (dex-iget-object p "~Path;" "verbs" "[B") 0 (dex-iget p "~Path;" "verbCount" "I"))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-iget p "~Path;" "pointCount" "I")) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-aget (dex-iget-object p "~Path;" "points" "[F") i)))))
  (:method "drawColor" "(I)V" (color) (:public)
    (dex-invoke-virtual this :self "drawColor" "(I~BlendMode;)V" color
      (dex-sget-object "~BlendMode;" "SRC_OVER" "~BlendMode;")))
  (:method "drawColor" "(J)V" (color) (:public)
    (dex-invoke-virtual this :self "drawColor" "(I~BlendMode;)V"
      (dex-invoke-static "~Color;" "toArgb" "(J)I" color)
      (dex-sget-object "~BlendMode;" "SRC_OVER" "~BlendMode;")))
  (:method "drawColor" "(I~PorterDuff$Mode;)V" (color mode) (:public)
    (dex-invoke-virtual this :self "drawColor" "(I~BlendMode;)V" color
      (dex-invoke-static "~BlendMode;" "fromPorterDuff" "(~PorterDuff$Mode;)~BlendMode;" mode)))
  (:method "drawColor" "(I~BlendMode;)V" (color mode) (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_COLOR" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V" color)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-invoke-virtual mode "~BlendMode;" "skia" "()I")))
  (:method "drawColor" "(J~BlendMode;)V" (color mode) (:public)
    (dex-invoke-virtual this :self "drawColor" "(I~BlendMode;)V"
      (dex-invoke-static "~Color;" "toArgb" "(J)I" color) mode))
  (:method "drawARGB" "(IIII)V" (a r g b) (:public)
    (dex-invoke-virtual this :self "drawColor" "(I)V" (dex-invoke-static "~Color;" "argb" "(IIII)I" a r g b)))
  (:method "drawRGB" "(III)V" (r g b) (:public)
    (dex-invoke-virtual this :self "drawColor" "(I)V" (dex-invoke-static "~Color;" "rgb" "(III)I" r g b)))
  (:method "drawPaint" "(~Paint;)V" (paint) (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_PAINT" "B"))
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawRect" "(FFFF~Paint;)V" (left top right bottom paint) (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_RECT" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" left)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" top)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" right)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" bottom)
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawRect" "(~RectF;~Paint;)V" (r paint) (:public)
    (dex-invoke-virtual this :self "drawRect" "(FFFF~Paint;)V" (dex-iget r "~RectF;" "left" "F")
      (dex-iget r "~RectF;" "top" "F") (dex-iget r "~RectF;" "right" "F") (dex-iget r "~RectF;" "bottom" "F")
      paint))
  (:method "drawRect" "(~Rect;~Paint;)V" (r paint) (:public)
    (dex-invoke-virtual this :self "drawRect" "(FFFF~Paint;)V"
      (dex-int-to-float (dex-iget r "~Rect;" "left" "I")) (dex-int-to-float (dex-iget r "~Rect;" "top" "I"))
      (dex-int-to-float (dex-iget r "~Rect;" "right" "I"))
      (dex-int-to-float (dex-iget r "~Rect;" "bottom" "I")) paint))
  (:method "drawRoundRect" "(FFFFFF~Paint;)V" (left top right bottom rx ry paint) (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_RRECT" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" left)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" top)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" right)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" bottom)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" rx)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" ry)
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawRoundRect" "(~RectF;FF~Paint;)V" (r rx ry paint) (:public)
    (dex-invoke-virtual this :self "drawRoundRect" "(FFFFFF~Paint;)V" (dex-iget r "~RectF;" "left" "F")
      (dex-iget r "~RectF;" "top" "F") (dex-iget r "~RectF;" "right" "F") (dex-iget r "~RectF;" "bottom" "F")
      rx ry paint))
  (:method "drawDoubleRoundRect" "(~RectF;FF~RectF;FF~Paint;)V"
      (outer outer-rx outer-ry inner inner-rx inner-ry paint) (:public)
    (dex-invoke-virtual this :self "drawDoubleRoundRect" "(~RectF;[F~RectF;[F~Paint;)V" outer
      (java-array "[F" outer-rx outer-ry outer-rx outer-ry outer-rx outer-ry outer-rx outer-ry) inner
      (java-array "[F" inner-rx inner-ry inner-rx inner-ry inner-rx inner-ry inner-rx inner-ry) paint))
  (:method "drawDoubleRoundRect" "(~RectF;[F~RectF;[F~Paint;)V" (outer outer-radii inner inner-radii paint)
      (:public)
    (let ((p (java-new "~Path;" "()V")))
      (dex-invoke-virtual p "~Path;" "addRoundRect" "(~RectF;[F~Path$Direction;)V" outer outer-radii
        (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
      (dex-invoke-virtual p "~Path;" "addRoundRect" "(~RectF;[F~Path$Direction;)V" inner inner-radii
        (dex-sget-object "~Path$Direction;" "CCW" "~Path$Direction;"))
      (dex-invoke-virtual p "~Path;" "setFillType" "(~Path$FillType;)V"
        (dex-sget-object "~Path$FillType;" "EVEN_ODD" "~Path$FillType;"))
      (java-self "drawPath" this p paint)))
  (:method "drawOval" "(FFFF~Paint;)V" (left top right bottom paint) (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_OVAL" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" left)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" top)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" right)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" bottom)
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawOval" "(~RectF;~Paint;)V" (oval paint) (:public)
    (dex-invoke-virtual this :self "drawOval" "(FFFF~Paint;)V" (dex-iget oval "~RectF;" "left" "F")
      (dex-iget oval "~RectF;" "top" "F") (dex-iget oval "~RectF;" "right" "F")
      (dex-iget oval "~RectF;" "bottom" "F") paint))
  (:method "drawCircle" "(FFF~Paint;)V" (cx cy radius paint) (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_CIRCLE" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" cx)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" cy)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" radius)
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawArc" "(FFFFFFZ~Paint;)V" (left top right bottom start-angle sweep-angle use-center paint)
      (:public)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_ARC" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" left)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" top)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" right)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" bottom)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" start-angle)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" sweep-angle)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" (if (dex-if-nez use-center) 1 0))
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawArc" "(~RectF;FFZ~Paint;)V" (oval start-angle sweep-angle use-center paint) (:public)
    (dex-invoke-virtual this :self "drawArc" "(FFFFFFZ~Paint;)V" (dex-iget oval "~RectF;" "left" "F")
      (dex-iget oval "~RectF;" "top" "F") (dex-iget oval "~RectF;" "right" "F")
      (dex-iget oval "~RectF;" "bottom" "F") start-angle sweep-angle use-center paint))
  (:method "drawLine" "(FFFF~Paint;)V" (start-x start-y stop-x stop-y paint) (:public)
    (dex-invoke-virtual this :self "drawLines" "([FII~Paint;)V"
      (java-array "[F" start-x start-y stop-x stop-y) 0 4 paint))
  (:method "drawLines" "([FII~Paint;)V" (pts offset count paint) (:public)
    (setq count (dex-and-int count (dex-not-int 3)))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_LINES" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V" count)
    (let* ((i 0))
      (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-aget pts (dex-add-int offset i)))))
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawLines" "([F~Paint;)V" (pts paint) (:public)
    (dex-invoke-virtual this :self "drawLines" "([FII~Paint;)V" pts 0 (dex-array-length pts) paint))
  (:method "drawPoint" "(FF~Paint;)V" (x y paint) (:public)
    (dex-invoke-virtual this :self "drawPoints" "([FII~Paint;)V" (java-array "[F" x y) 0 2 paint))
  (:method "drawPoints" "([FII~Paint;)V" (pts offset count paint) (:public)
    (setq count (dex-and-int count (dex-not-int 1)))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_POINTS" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V" count)
    (let* ((i 0))
      (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-aget pts (dex-add-int offset i)))))
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawPoints" "([F~Paint;)V" (pts paint) (:public)
    (dex-invoke-virtual this :self "drawPoints" "([FII~Paint;)V" pts 0 (dex-array-length pts) paint))
  (:method "drawPath" "(~Path;~Paint;)V" (path paint) (:public)
    (when (and
            (dex-if-nez (dex-invoke-virtual path "~Path;" "isEmpty" "()Z"))
            (not (dex-if-nez (dex-invoke-virtual path "~Path;" "isInverseFillType" "()Z"))))
      (java-return))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_PATH" "B"))
    (java-self "writePath" this path)
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "drawBitmap" "(~Bitmap;FF~Paint;)V" (bitmap left top paint) (:public)
    (dex-invoke-virtual this :self "drawBitmap" "(~Bitmap;~Rect;~RectF;~Paint;)V" bitmap 0
      (java-new "~RectF;" "(FFFF)V" left top
        (dex-add-float left (dex-int-to-float (dex-invoke-virtual bitmap "~Bitmap;" "getWidth" "()I")))
        (dex-add-float top (dex-int-to-float (dex-invoke-virtual bitmap "~Bitmap;" "getHeight" "()I")))) paint))
  (:method "drawBitmap" "(~Bitmap;~Rect;~RectF;~Paint;)V" (bitmap src dst paint) (:public)
    (dex-invoke-virtual (java-field "list") "~DisplayList;" "addBitmap" "(~Bitmap;)V" bitmap)
    (let ((s (if (dex-if-nez src)
               src
               (java-new "~Rect;" "(IIII)V" 0 0 (dex-invoke-virtual bitmap "~Bitmap;" "getWidth" "()I")
                 (dex-invoke-virtual bitmap "~Bitmap;" "getHeight" "()I")))))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
        (dex-sget-byte "~DisplayList;" "DRAW_BITMAP" "B"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V"
        (dex-invoke-virtual bitmap "~Bitmap;" "id" "()I"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-int-to-float (dex-iget s "~Rect;" "left" "I")))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-int-to-float (dex-iget s "~Rect;" "top" "I")))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-int-to-float (dex-iget s "~Rect;" "right" "I")))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-int-to-float (dex-iget s "~Rect;" "bottom" "I")))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-iget dst "~RectF;" "left" "F"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-iget dst "~RectF;" "top" "F"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-iget dst "~RectF;" "right" "F"))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
        (dex-iget dst "~RectF;" "bottom" "F"))
      (dex-invoke-virtual (if (dex-if-nez paint) paint (java-sget "DEFAULT_BITMAP_PAINT")) "~Paint;" "write"
        "(~DisplayList$Writer;)V" (java-field "w"))))
  (:method "drawBitmap" "(~Bitmap;~Rect;~Rect;~Paint;)V" (bitmap src dst paint) (:public)
    (dex-invoke-virtual this :self "drawBitmap" "(~Bitmap;~Rect;~RectF;~Paint;)V" bitmap src
      (java-new "~RectF;" "(~Rect;)V" dst) paint))
  (:method "drawBitmap" "(~Bitmap;~Matrix;~Paint;)V" (bitmap m paint) (:public)
    (dex-invoke-virtual this :self "save" "()I")
    (java-self "concat" this m)
    (dex-invoke-virtual this :self "drawBitmap" "(~Bitmap;FF~Paint;)V" bitmap (dex-int-to-float 0)
      (dex-int-to-float 0) paint)
    (java-self "restore" this))
  (:method "drawBitmap" "([IIIFFIIZ~Paint;)V" (colors offset stride x y width height has-alpha paint)
      (:public)
    (let ((b (dex-invoke-static "~Bitmap;" "createBitmap" "(II~Bitmap$Config;)~Bitmap;" width height
               (dex-sget-object "~Bitmap$Config;" "ARGB_8888" "~Bitmap$Config;"))))
      (dex-invoke-virtual b "~Bitmap;" "setPixels" "([IIIIIII)V" colors offset stride 0 0 width height)
      (dex-invoke-virtual this :self "drawBitmap" "(~Bitmap;FF~Paint;)V" b x y paint)))
  (:method "drawBitmap" "([IIIIIIIZ~Paint;)V" (colors offset stride x y width height has-alpha paint)
      (:public)
    (dex-invoke-virtual this :self "drawBitmap" "([IIIFFIIZ~Paint;)V" colors offset stride
      (dex-int-to-float x) (dex-int-to-float y) width height has-alpha paint))
  (:method "drawBitmapMesh" "(~Bitmap;II[FI[II~Paint;)V"
      (bitmap mesh-width mesh-height verts vert-offset colors color-offset paint) (:public)
    (java-static "unsupported" (dex-const-string "drawBitmapMesh")))
  (:method "drawVertices" "(~Canvas$VertexMode;I[FI[FI[II[SII~Paint;)V"
      (mode vertex-count verts vert-offset texs tex-offset colors color-offset indices index-offset
        index-count paint) (:public)
    (java-static "unsupported" (dex-const-string "drawVertices")))
  (:method "drawPatch" "(~NinePatch;~Rect;~Paint;)V" (patch dst paint) (:public)
    (dex-invoke-virtual patch "~NinePatch;" "drawStretched" "(~Canvas;~RectF;~Paint;)V" this
      (java-new "~RectF;" "(~Rect;)V" dst) paint))
  (:method "drawPatch" "(~NinePatch;~RectF;~Paint;)V" (patch dst paint) (:public)
    (dex-invoke-virtual patch "~NinePatch;" "drawStretched" "(~Canvas;~RectF;~Paint;)V" this dst paint))
  (:method "unsupported" "(~String;)V" (what) (:static)
    (when (dex-if-nez (dex-invoke-interface (java-sget "WARNED") "~Set;" "add" "(~Object;)Z" what))
      (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "snx")
        (java-string "Canvas." ("~String;" what) " draws nothing yet"))))
  (:method "drawPicture" "(~Picture;)V" (picture) (:public)
    (dex-invoke-virtual this :self "save" "()I")
    (dex-invoke-virtual (java-field "list") "~DisplayList;" "addChildList" "(~DisplayList;)V"
      (dex-invoke-virtual picture "~Picture;" "list" "()~DisplayList;"))
    (java-self "restore" this))
  (:method "drawPicture" "(~Picture;~RectF;)V" (picture dst) (:public)
    (dex-invoke-virtual this :self "save" "()I")
    (java-self "translate" this (dex-iget dst "~RectF;" "left" "F") (dex-iget dst "~RectF;" "top" "F"))
    (when (and
            (dex-if-gtz (dex-invoke-virtual picture "~Picture;" "getWidth" "()I"))
            (dex-if-gtz (dex-invoke-virtual picture "~Picture;" "getHeight" "()I")))
      (dex-invoke-virtual this :self "scale" "(FF)V"
        (dex-div-float (dex-invoke-virtual dst "~RectF;" "width" "()F")
          (dex-int-to-float (dex-invoke-virtual picture "~Picture;" "getWidth" "()I")))
        (dex-div-float (dex-invoke-virtual dst "~RectF;" "height" "()F")
          (dex-int-to-float (dex-invoke-virtual picture "~Picture;" "getHeight" "()I")))))
    (dex-invoke-virtual this :self "drawPicture" "(~Picture;)V" picture)
    (java-self "restore" this))
  (:method "drawPicture" "(~Picture;~Rect;)V" (picture dst) (:public)
    (dex-invoke-virtual this :self "drawPicture" "(~Picture;~RectF;)V" picture
      (java-new "~RectF;" "(~Rect;)V" dst)))
  (:method "drawRenderNode" "(~RenderNode;)V" (render-node) (:public)
    (dex-invoke-virtual (java-field "list") "~DisplayList;" "addChild" "(~RenderNode;)V" render-node))
  (:method "glyphRun" "([CIIIIFFZ~Paint;Z)V" (text start count ctx-start ctx-end x y rtl paint aligned)
      (:private)
    (when (dex-if-lez count) (java-return))
    (let ((font (dex-invoke-virtual paint "~Paint;" "font" "()I")))
      (let ((glyphs (dex-new-array "[I" (dex-mul-int count 2))))
        (let ((pos (dex-new-array "[F" (dex-mul-int count 4))))
          (let ((total (dex-new-array "[F" 1)))
            (let ((n (dex-invoke-static "~Text;" "shape" "(IFFF[CIIIIZ[I[F[F[F)I" font
                       (dex-invoke-virtual paint "~Paint;" "getTextSize" "()F")
                       (dex-invoke-virtual paint "~Paint;" "getTextScaleX" "()F")
                       (dex-invoke-virtual paint "~Paint;" "getLetterSpacing" "()F") text start count
                       ctx-start ctx-end rtl glyphs pos 0 total)))
              (when (dex-if-gt n (dex-array-length glyphs))
                (progn
                  (setq glyphs (dex-new-array "[I" n))
                  (setq pos (dex-new-array "[F" (dex-mul-int 2 n)))
                  (dex-invoke-static "~Text;" "shape" "(IFFF[CIIIIZ[I[F[F[F)I" font
                    (dex-invoke-virtual paint "~Paint;" "getTextSize" "()F")
                    (dex-invoke-virtual paint "~Paint;" "getTextScaleX" "()F")
                    (dex-invoke-virtual paint "~Paint;" "getLetterSpacing" "()F") text start count ctx-start
                    ctx-end rtl glyphs pos 0 total)))
              (when (dex-if-nez aligned)
                (if (dex-if-eq (dex-invoke-virtual paint "~Paint;" "getTextAlign" "()~Paint$Align;")
                      (dex-sget-object "~Paint$Align;" "CENTER" "~Paint$Align;"))
                  (setq x (dex-sub-float x (dex-div-float (dex-aget total 0) (dex-int-to-float 2))))
                  (when (dex-if-eq (dex-invoke-virtual paint "~Paint;" "getTextAlign" "()~Paint$Align;")
                          (dex-sget-object "~Paint$Align;" "RIGHT" "~Paint$Align;"))
                    (setq x (dex-sub-float x (dex-aget total 0))))))
              (java-self "glyphs" this font paint glyphs pos n x y)
              (when (or
                      (dex-if-nez (dex-invoke-virtual paint "~Paint;" "isUnderlineText" "()Z"))
                      (dex-if-nez (dex-invoke-virtual paint "~Paint;" "isStrikeThruText" "()Z")))
                (let ((line (java-new "~Paint;" "(~Paint;)V" paint)))
                  (dex-invoke-virtual line "~Paint;" "setStyle" "(~Paint$Style;)V"
                    (dex-sget-object "~Paint$Style;" "FILL" "~Paint$Style;"))
                  (let ((thick (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 1)
                                 (dex-invoke-virtual paint "~Paint;" "getUnderlineThickness" "()F"))))
                    (when (dex-if-nez (dex-invoke-virtual paint "~Paint;" "isUnderlineText" "()Z"))
                      (let ((uy (dex-add-float y (dex-invoke-virtual paint "~Paint;" "getUnderlinePosition"
                                                   "()F"))))
                        (dex-invoke-virtual this :self "drawRect" "(FFFF~Paint;)V" x uy
                          (dex-add-float x (dex-aget total 0)) (dex-add-float uy thick) line)))
                    (when (dex-if-nez (dex-invoke-virtual paint "~Paint;" "isStrikeThruText" "()Z"))
                      (let ((sy (dex-add-float y (dex-invoke-virtual paint "~Paint;" "getStrikeThruPosition"
                                                   "()F"))))
                        (dex-invoke-virtual this :self "drawRect" "(FFFF~Paint;)V" x sy
                          (dex-add-float x (dex-aget total 0)) (dex-add-float sy thick) line))))))))))))
  (:method "glyphs" "(I~Paint;[I[FIFF)V" (font paint glyphs pos n x y) (:private)
    (when (dex-if-eqz n) (java-return))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-sget-byte "~DisplayList;" "DRAW_GLYPHS" "B"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V" font)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
      (dex-invoke-virtual paint "~Paint;" "getTextSize" "()F"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
      (dex-invoke-virtual paint "~Paint;" "getTextScaleX" "()F"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
      (dex-invoke-virtual paint "~Paint;" "skew" "()F"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (if (dex-if-nez (dex-invoke-virtual paint "~Paint;" "fakeBold" "()Z")) 1 0))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V" n)
    (let* ((i 0))
      (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V" (dex-aget glyphs i))))
    (let* ((i-2 0))
      (java-loop ((dex-if-lt i-2 n) (setq i-2 (dex-add-int i-2 1)))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-add-float x (dex-aget pos (dex-mul-int 2 i-2))))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-add-float y (dex-aget pos (dex-add-int (dex-mul-int 2 i-2) 1))))))
    (dex-invoke-virtual paint "~Paint;" "write" "(~DisplayList$Writer;)V" (java-field "w")))
  (:method "chars" "(~CharSequence;II)[C" (text start end) (:private :static)
    (let ((c (dex-new-array "[C" (dex-sub-int end start))))
      (dex-invoke-static "~TextUtils;" "getChars" "(~CharSequence;II[CI)V" text start end c 0)
      (java-return c)))
  (:method "drawText" "([CIIFF~Paint;)V" (text index count x y paint) (:public)
    (java-self "glyphRun" this text index count index (dex-add-int index count) x y 0 paint 1))
  (:method "drawText" "(~String;FF~Paint;)V" (text x y paint) (:public)
    (dex-invoke-virtual this :self "drawText" "([CIIFF~Paint;)V"
      (dex-invoke-virtual text "~String;" "toCharArray" "()[C") 0
      (dex-invoke-virtual text "~String;" "length" "()I") x y paint))
  (:method "drawText" "(~String;IIFF~Paint;)V" (text start end x y paint) (:public)
    (dex-invoke-virtual this :self "drawText" "([CIIFF~Paint;)V" (java-static "chars" text start end) 0
      (dex-sub-int end start) x y paint))
  (:method "drawText" "(~CharSequence;IIFF~Paint;)V" (text start end x y paint) (:public)
    (dex-invoke-virtual this :self "drawText" "([CIIFF~Paint;)V" (java-static "chars" text start end) 0
      (dex-sub-int end start) x y paint))
  (:method "drawTextRun" "([CIIIIFFZ~Paint;)V" (text index count context-index context-count x y is-rtl paint)
      (:public)
    (java-self "glyphRun" this text index count context-index (dex-add-int context-index context-count) x y
      is-rtl paint 1))
  (:method "drawTextRun" "(~CharSequence;IIIIFFZ~Paint;)V"
      (text start end context-start context-end x y is-rtl paint) (:public)
    (let ((c (java-static "chars" text context-start context-end)))
      (java-self "glyphRun" this c (dex-sub-int start context-start) (dex-sub-int end start) 0
        (dex-array-length c) x y is-rtl paint 1)))
  (:method "drawTextRun" "(~MeasuredText;IIIIFFZ~Paint;)V"
      (text start end context-start context-end x y is-rtl paint) (:public)
    (dex-invoke-virtual this :self "drawTextRun" "([CIIIIFFZ~Paint;)V"
      (dex-invoke-virtual text "~MeasuredText;" "text" "()[C") start (dex-sub-int end start) context-start
      (dex-sub-int context-end context-start) x y is-rtl paint))
  (:method "drawPosText" "([CII[F~Paint;)V" (text index count pos paint) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual this :self "drawText" "([CIIFF~Paint;)V" text (dex-add-int index i) 1
          (dex-aget pos (dex-mul-int 2 i)) (dex-aget pos (dex-add-int (dex-mul-int 2 i) 1)) paint))))
  (:method "drawPosText" "(~String;[F~Paint;)V" (text pos paint) (:public)
    (dex-invoke-virtual this :self "drawPosText" "([CII[F~Paint;)V"
      (dex-invoke-virtual text "~String;" "toCharArray" "()[C") 0
      (dex-invoke-virtual text "~String;" "length" "()I") pos paint))
  (:method "drawTextOnPath" "([CII~Path;FF~Paint;)V" (text index count path h-offset v-offset paint) (:public)
    (let ((m (java-new "~PathMeasure;" "(~Path;Z)V" path 0)))
      (let ((adv (dex-new-array "[F" count)))
        (let ((p (dex-new-array "[F" 2)))
          (let ((tan (dex-new-array "[F" 2)))
            (dex-invoke-virtual paint "~Paint;" "getTextWidths" "([CII[F)I" text index count adv)
            (let ((d h-offset))
              (let* ((i 0))
                (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
                  (when (not (dex-if-nez (dex-invoke-virtual m "~PathMeasure;" "getPosTan" "(F[F[F)Z"
                                           (dex-add-float d (dex-div-float (dex-aget adv i)
                                                              (dex-int-to-float 2))) p tan)))
                    (return-from break))
                  (dex-invoke-virtual this :self "save" "()I")
                  (java-self "translate" this (dex-aget p 0) (dex-aget p 1))
                  (dex-invoke-virtual this :self "rotate" "(F)V"
                    (dex-double-to-float (dex-invoke-static "~Math;" "toDegrees" "(D)D"
                                           (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                             (dex-float-to-double (dex-aget tan 1))
                                             (dex-float-to-double (dex-aget tan 0))))))
                  (dex-invoke-virtual this :self "drawText" "([CIIFF~Paint;)V" text (dex-add-int index i) 1
                    (dex-div-float (dex-neg-float (dex-aget adv i)) (dex-int-to-float 2)) v-offset paint)
                  (java-self "restore" this)
                  (setq d (dex-add-float d (dex-aget adv i)))))))))))
  (:method "drawTextOnPath" "(~String;~Path;FF~Paint;)V" (text path h-offset v-offset paint) (:public)
    (dex-invoke-virtual this :self "drawTextOnPath" "([CII~Path;FF~Paint;)V"
      (dex-invoke-virtual text "~String;" "toCharArray" "()[C") 0
      (dex-invoke-virtual text "~String;" "length" "()I") path h-offset v-offset paint))
  (:method "drawGlyphs" "([II[FII~Font;~Paint;)V"
      (glyph-ids glyph-id-offset positions position-offset glyph-count font paint) (:public)
    (let ((g (dex-invoke-static "~Arrays;" "copyOfRange" "([III)[I" glyph-ids glyph-id-offset
               (dex-add-int glyph-id-offset glyph-count))))
      (let ((p (dex-invoke-static "~Arrays;" "copyOfRange" "([FII)[F" positions position-offset
                 (dex-add-int position-offset (dex-mul-int 2 glyph-count)))))
        (java-self "glyphs" this (dex-invoke-virtual font "~Font;" "handle" "()I") paint g p glyph-count
          (dex-int-to-float 0) (dex-int-to-float 0)))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "DEFAULT_BITMAP_PAINT"
      (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I")))
    (java-sput "WARNED" (dex-invoke-static "~ConcurrentHashMap;" "newKeySet"
                          "()Ljava/util/concurrent/ConcurrentHashMap$KeySetView;"))))
(java-class "~Canvas$EdgeType;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Canvas;")
  (:enums "BW" "AA")
  (:field "$VALUES" "[~Canvas$EdgeType;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "BW" :self (java-new :self "(~String;I)V" (dex-const-string "BW") 0))
    (dex-sput-object :self "AA" :self (java-new :self "(~String;I)V" (dex-const-string "AA") 1))
    (let ((%values (dex-new-array "[~Canvas$EdgeType;" 2)))
      (dex-aput-object %values 0 (dex-sget-object :self "BW" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "AA" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Canvas$VertexMode;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Canvas;")
  (:enums "TRIANGLES" "TRIANGLE_STRIP" "TRIANGLE_FAN")
  (:field "$VALUES" "[~Canvas$VertexMode;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "TRIANGLES" :self (java-new :self "(~String;I)V" (dex-const-string "TRIANGLES") 0))
    (dex-sput-object :self "TRIANGLE_STRIP"
      :self (java-new :self "(~String;I)V" (dex-const-string "TRIANGLE_STRIP") 1))
    (dex-sput-object :self "TRIANGLE_FAN"
      :self (java-new :self "(~String;I)V" (dex-const-string "TRIANGLE_FAN") 2))
    (let ((%values (dex-new-array "[~Canvas$VertexMode;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "TRIANGLES" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "TRIANGLE_STRIP" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "TRIANGLE_FAN" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Color;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("BLACK" -16777216) ("DKGRAY" -12303292) ("GRAY" -7829368) ("LTGRAY" -3355444) ("WHITE" -1)
    ("RED" -65536) ("GREEN" -16711936) ("BLUE" -16776961) ("YELLOW" -256) ("CYAN" -16711681)
    ("MAGENTA" -65281) ("TRANSPARENT" 0))
  (:field "c" "[F" (:private :final))
  (:field "cs" "~ColorSpace;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0)
      (dex-int-to-float 0) (dex-int-to-float 1)))
  (:method "<init>" "(FFFF)V" (r g b a) (:private :constructor)
    (dex-invoke-direct this :self "<init>" "([F~ColorSpace;)V" (java-array "[F" r g b a)
      (dex-invoke-static "~ColorSpace;" "get" "(~ColorSpace$Named;)~ColorSpace;"
        (dex-sget-object "~ColorSpace$Named;" "SRGB" "~ColorSpace$Named;"))))
  (:method "<init>" "([F~ColorSpace;)V" (c cs) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "c" c)
    (java-set-field "cs" cs))
  (:method "alpha" "(I)I" (color) (:public :static) (java-return (dex-ushr-int color 24)))
  (:method "red" "(I)I" (color) (:public :static) (java-return (dex-and-int (dex-shr-int color 16) 255)))
  (:method "green" "(I)I" (color) (:public :static) (java-return (dex-and-int (dex-shr-int color 8) 255)))
  (:method "blue" "(I)I" (color) (:public :static) (java-return (dex-and-int color 255)))
  (:method "rgb" "(III)I" (red green blue) (:public :static)
    (java-return (dex-or-int (dex-or-int (dex-or-int -16777216 (dex-shl-int red 16)) (dex-shl-int green 8))
                   blue)))
  (:method "rgb" "(FFF)I" (red green blue) (:public :static)
    (java-return (dex-invoke-static :self "argb" "(FFFF)I" (dex-const-float #x3F800000) red green blue)))
  (:method "argb" "(IIII)I" (alpha red green blue) (:public :static)
    (java-return (dex-or-int
                   (dex-or-int (dex-or-int (dex-shl-int alpha 24) (dex-shl-int red 16)) (dex-shl-int green 8))
                   blue)))
  (:method "argb" "(FFFF)I" (alpha red green blue) (:public :static)
    (java-return (dex-or-int
                   (dex-or-int
                     (dex-or-int
                       (dex-shl-int
                         (dex-float-to-int (dex-add-float (dex-mul-float alpha (dex-int-to-float 255))
                                             (dex-const-float #x3F000000))) 24)
                       (dex-shl-int
                         (dex-float-to-int (dex-add-float (dex-mul-float red (dex-int-to-float 255))
                                             (dex-const-float #x3F000000))) 16))
                     (dex-shl-int
                       (dex-float-to-int (dex-add-float (dex-mul-float green (dex-int-to-float 255))
                                           (dex-const-float #x3F000000))) 8))
                   (dex-float-to-int (dex-add-float (dex-mul-float blue (dex-int-to-float 255))
                                       (dex-const-float #x3F000000))))))
  (:method "luminance" "(I)F" (color) (:public :static)
    (let ((r (java-static "lin" (dex-div-double
                                  (dex-int-to-double (dex-invoke-static :self "red" "(I)I" color))
                                  (dex-const-double #x406FE00000000000)))))
      (let ((g (java-static "lin" (dex-div-double
                                    (dex-int-to-double (dex-invoke-static :self "green" "(I)I" color))
                                    (dex-const-double #x406FE00000000000)))))
        (let ((b (java-static "lin" (dex-div-double
                                      (dex-int-to-double (dex-invoke-static :self "blue" "(I)I" color))
                                      (dex-const-double #x406FE00000000000)))))
          (java-return (dex-double-to-float (dex-add-double
                                              (dex-add-double
                                                (dex-mul-double (dex-const-double #x3FCB367A0F9096BC) r)
                                                (dex-mul-double (dex-const-double #x3FE6E2EB1C432CA5) g))
                                              (dex-mul-double (dex-const-double #x3FB27BB2FEC56D5D) b))))))))
  (:method "luminance" "(J)F" (color) (:public :static)
    (when (dex-if-ne
            (dex-invoke-virtual (java-static "colorSpace" color) "~ColorSpace;" "getModel"
              "()~ColorSpace$Model;") (dex-sget-object "~ColorSpace$Model;" "RGB" "~ColorSpace$Model;"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "The specified color must be encoded in an RGB color space"))))
    (let ((l (dex-add-double
               (dex-add-double
                 (dex-mul-double (dex-const-double #x3FCB367A0F9096BC)
                   (java-static "lin" (dex-float-to-double (dex-invoke-static :self "red" "(J)F" color))))
                 (dex-mul-double (dex-const-double #x3FE6E2EB1C432CA5)
                   (java-static "lin" (dex-float-to-double (dex-invoke-static :self "green" "(J)F" color)))))
               (dex-mul-double (dex-const-double #x3FB27BB2FEC56D5D)
                 (java-static "lin" (dex-float-to-double (dex-invoke-static :self "blue" "(J)F" color)))))))
      (java-return (dex-double-to-float (dex-invoke-static "~Math;" "max" "(DD)D" (dex-int-to-double 0)
                                          (dex-invoke-static "~Math;" "min" "(DD)D" (dex-int-to-double 1) l))))))
  (:method "isWideGamut" "(J)Z" (color) (:public :static)
    (java-return (dex-invoke-virtual (java-static "colorSpace" color) "~ColorSpace;" "isWideGamut" "()Z")))
  (:method "lin" "(D)D" (c) (:private :static)
    (java-return (if (dex-if-lez (dex-cmpg-double c (dex-const-double #x3FA4B5DCC63F1412)))
                   (dex-div-double c (dex-const-double #x4029D70A3D70A3D7))
                   (dex-invoke-static "~Math;" "pow" "(DD)D"
                     (dex-div-double (dex-add-double c (dex-const-double #x3FAC28F5C28F5C29))
                       (dex-const-double #x3FF0E147AE147AE1)) (dex-const-double #x4003333333333333)))))
  (:method "pack" "(I)J" (color) (:public :static)
    (java-return (dex-shl-long (dex-and-long (dex-int-to-long color) 4294967295) 32)))
  (:method "pack" "(FFF)J" (red green blue) (:public :static)
    (java-return (dex-invoke-static :self "pack" "(FFFF)J" red green blue (dex-const-float #x3F800000))))
  (:method "pack" "(FFFF)J" (red green blue alpha) (:public :static)
    (java-return (dex-invoke-static :self "pack" "(I)J"
                   (dex-invoke-static :self "argb" "(FFFF)I" alpha red green blue))))
  (:method "pack" "(FFFF~ColorSpace;)J" (red green blue alpha color-space) (:public :static)
    (java-return (dex-invoke-static :self "pack" "(FFFF)J" red green blue alpha)))
  (:method "toArgb" "(J)I" (color) (:public :static)
    (when (dex-if-eqz (dex-cmp-long (dex-and-long color 63) (dex-int-to-long 0)))
      (java-return (dex-long-to-int (dex-ushr-long color 32))))
    (java-return (dex-invoke-static :self "argb" "(FFFF)I" (dex-invoke-static :self "alpha" "(J)F" color)
                   (dex-invoke-static :self "red" "(J)F" color) (dex-invoke-static :self "green" "(J)F" color)
                   (dex-invoke-static :self "blue" "(J)F" color))))
  (:method "convert" "(J~ColorSpace;)J" (color color-space) (:public :static) (java-return color))
  (:method "convert" "(I~ColorSpace;)J" (color color-space) (:public :static)
    (java-return (dex-invoke-static :self "pack" "(I)J" color)))
  (:method "isSrgb" "(J)Z" (color) (:public :static)
    (java-return (b2i (dex-if-eqz (dex-cmp-long (dex-and-long color 63) (dex-int-to-long 0))))))
  (:method "isInColorSpace" "(J~ColorSpace;)Z" (color cs) (:public :static) (java-return 1))
  (:method "colorSpace" "(J)~ColorSpace;" (color) (:public :static)
    (java-return (dex-invoke-static "~ColorSpace;" "get" "(~ColorSpace$Named;)~ColorSpace;"
                   (dex-sget-object "~ColorSpace$Named;" "SRGB" "~ColorSpace$Named;"))))
  (:method "red" "(J)F" (color) (:public :static)
    (java-return (if (dex-if-nez (java-static "isSrgb" color))
                   (dex-div-float
                     (dex-long-to-float (dex-and-long (dex-shr-long color 48) (dex-int-to-long 255)))
                     (dex-const-float #x437F0000))
                   (java-static "half" (dex-int-to-short (dex-long-to-int (dex-shr-long color 48)))))))
  (:method "green" "(J)F" (color) (:public :static)
    (java-return (if (dex-if-nez (java-static "isSrgb" color))
                   (dex-div-float
                     (dex-long-to-float (dex-and-long (dex-shr-long color 40) (dex-int-to-long 255)))
                     (dex-const-float #x437F0000))
                   (java-static "half" (dex-int-to-short (dex-long-to-int (dex-shr-long color 32)))))))
  (:method "blue" "(J)F" (color) (:public :static)
    (java-return (if (dex-if-nez (java-static "isSrgb" color))
                   (dex-div-float
                     (dex-long-to-float (dex-and-long (dex-shr-long color 32) (dex-int-to-long 255)))
                     (dex-const-float #x437F0000))
                   (java-static "half" (dex-int-to-short (dex-long-to-int (dex-shr-long color 16)))))))
  (:method "alpha" "(J)F" (color) (:public :static)
    (java-return (if (dex-if-nez (java-static "isSrgb" color))
                   (dex-div-float
                     (dex-long-to-float (dex-and-long (dex-shr-long color 56) (dex-int-to-long 255)))
                     (dex-const-float #x437F0000))
                   (dex-div-float
                     (dex-long-to-float (dex-and-long (dex-shr-long color 6) (dex-int-to-long 1023)))
                     (dex-const-float #x447FC000)))))
  (:method "half" "(S)F" (h) (:static) (java-return (dex-invoke-static "~Float;" "float16ToFloat" "(S)F" h)))
  (:method "valueOf" "(I)~Color;" (color) (:public :static)
    (java-return (java-new :self "(FFFF)V"
                   (dex-div-float (dex-int-to-float (dex-invoke-static :self "red" "(I)I" color))
                     (dex-const-float #x437F0000))
                   (dex-div-float (dex-int-to-float (dex-invoke-static :self "green" "(I)I" color))
                     (dex-const-float #x437F0000))
                   (dex-div-float (dex-int-to-float (dex-invoke-static :self "blue" "(I)I" color))
                     (dex-const-float #x437F0000))
                   (dex-div-float (dex-int-to-float (dex-invoke-static :self "alpha" "(I)I" color))
                     (dex-const-float #x437F0000)))))
  (:method "valueOf" "(J)~Color;" (color) (:public :static)
    (java-return (java-new :self "(FFFF)V" (dex-invoke-static :self "red" "(J)F" color)
                   (dex-invoke-static :self "green" "(J)F" color)
                   (dex-invoke-static :self "blue" "(J)F" color)
                   (dex-invoke-static :self "alpha" "(J)F" color))))
  (:method "valueOf" "(FFF)~Color;" (r g b) (:public :static)
    (java-return (java-new :self "(FFFF)V" r g b (dex-int-to-float 1))))
  (:method "valueOf" "(FFFF)~Color;" (r g b a) (:public :static)
    (java-return (java-new :self "(FFFF)V" r g b a)))
  (:method "valueOf" "([F~ColorSpace;)~Color;" (components color-space) (:public :static)
    (let ((n (dex-add-int (dex-invoke-virtual color-space "~ColorSpace;" "getComponentCount" "()I") 1)))
      (when (dex-if-lt (dex-array-length components) n)
        (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                     (java-string "Received a component array of length " ("I" (dex-array-length components))
                       " but the color model requires " ("I" n) " (including alpha)"))))
      (java-return (java-new :self "([F~ColorSpace;)V"
                     (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" components n) color-space))))
  (:method "toArgb" "()I" () (:public)
    (java-return (dex-invoke-static :self "argb" "(FFFF)I" (dex-invoke-virtual this :self "alpha" "()F")
                   (dex-invoke-virtual this :self "red" "()F") (dex-invoke-virtual this :self "green" "()F")
                   (dex-invoke-virtual this :self "blue" "()F"))))
  (:method "pack" "()J" () (:public)
    (java-return (dex-invoke-static :self "pack" "(I)J" (dex-invoke-virtual this :self "toArgb" "()I"))))
  (:method "red" "()F" () (:public) (java-return (dex-aget (java-field "c") 0)))
  (:method "green" "()F" () (:public) (java-return (dex-aget (java-field "c") 1)))
  (:method "blue" "()F" () (:public) (java-return (dex-aget (java-field "c") 2)))
  (:method "alpha" "()F" () (:public)
    (java-return (dex-aget (java-field "c") (dex-sub-int (dex-array-length (java-field "c")) 1))))
  (:get "getColorSpace" "cs")
  (:delegate "getModel" "()~ColorSpace$Model;" () "cs")
  (:method "getComponentCount" "()I" () (:public) (java-return (dex-array-length (java-field "c"))))
  (:method "getComponent" "(I)F" (component) (:public) (java-return (dex-aget (java-field "c") component)))
  (:method "getComponents" "()[F" () (:public)
    (java-return (dex-check-cast "[F" (dex-invoke-virtual (java-field "c") "[F" "clone" "()~Object;"))))
  (:method "convert" "(~ColorSpace;)~Color;" (color-space) (:public)
    (let ((v (dex-invoke-virtual color-space "~ColorSpace;" "fromXyz" "([F)[F"
               (dex-invoke-virtual (java-field "cs") "~ColorSpace;" "toXyz" "([F)[F"
                 (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" (java-field "c")
                   (dex-sub-int (dex-array-length (java-field "c")) 1))))))
      (let ((out (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" v
                   (dex-add-int (dex-invoke-virtual color-space "~ColorSpace;" "getComponentCount" "()I") 1))))
        (let* ((%array-1 out) (%index-2 (dex-sub-int (dex-array-length out) 1)))
          (dex-aput %array-1 %index-2 (dex-invoke-virtual this :self "alpha" "()F")))
        (java-return (java-new :self "([F~ColorSpace;)V" out color-space)))))
  (:method "RGBToHSV" "(III[F)V" (red green blue hsv) (:public :static)
    (let ((r (dex-div-float (dex-int-to-float red) (dex-const-float #x437F0000))))
      (let ((g (dex-div-float (dex-int-to-float green) (dex-const-float #x437F0000))))
        (let ((b (dex-div-float (dex-int-to-float blue) (dex-const-float #x437F0000))))
          (let ((max (dex-invoke-static "~Math;" "max" "(FF)F" r
                       (dex-invoke-static "~Math;" "max" "(FF)F" g b))))
            (let ((min (dex-invoke-static "~Math;" "min" "(FF)F" r
                         (dex-invoke-static "~Math;" "min" "(FF)F" g b))))
              (let ((d (dex-sub-float max min)))
                (let ((h (if (dex-if-eqz (dex-cmpl-float d (dex-int-to-float 0)))
                           (dex-int-to-float 0)
                           (if (dex-if-eqz (dex-cmpl-float max r))
                             (dex-rem-float (dex-div-float (dex-sub-float g b) d) (dex-int-to-float 6))
                             (if (dex-if-eqz (dex-cmpl-float max g))
                               (dex-add-float (dex-div-float (dex-sub-float b r) d) (dex-int-to-float 2))
                               (dex-add-float (dex-div-float (dex-sub-float r g) d) (dex-int-to-float 4)))))))
                  (setq h (dex-mul-float h (dex-int-to-float 60)))
                  (when (dex-if-ltz (dex-cmpg-float h (dex-int-to-float 0)))
                    (setq h (dex-add-float h (dex-int-to-float 360))))
                  (let* ((%array-1 hsv) (%index-2 0)) (dex-aput %array-1 %index-2 h))
                  (let* ((%array-3 hsv) (%index-4 1))
                    (dex-aput %array-3 %index-4
                      (if (dex-if-eqz (dex-cmpl-float max (dex-int-to-float 0)))
                        (dex-int-to-float 0)
                        (dex-div-float d max))))
                  (let* ((%array-5 hsv) (%index-6 2)) (dex-aput %array-5 %index-6 max))))))))))
  (:method "colorToHSV" "(I[F)V" (color hsv) (:public :static)
    (java-static "RGBToHSV" (dex-invoke-static :self "red" "(I)I" color)
      (dex-invoke-static :self "green" "(I)I" color) (dex-invoke-static :self "blue" "(I)I" color) hsv))
  (:method "HSVToColor" "([F)I" (hsv) (:public :static)
    (java-return (dex-invoke-static :self "HSVToColor" "(I[F)I" 255 hsv)))
  (:method "HSVToColor" "(I[F)I" (alpha hsv) (:public :static)
    (let ((h (dex-rem-float
               (dex-add-float (dex-rem-float (dex-aget hsv 0) (dex-int-to-float 360)) (dex-int-to-float 360))
               (dex-int-to-float 360))))
      (let ((s (dex-aget hsv 1)))
        (let ((v (dex-aget hsv 2)))
          (let ((c (dex-mul-float v s)))
            (let ((x (dex-mul-float c (dex-sub-float (dex-int-to-float 1)
                                        (dex-invoke-static "~Math;" "abs" "(F)F"
                                          (dex-sub-float
                                            (dex-rem-float (dex-div-float h (dex-int-to-float 60))
                                              (dex-int-to-float 2)) (dex-int-to-float 1)))))))
              (let ((m (dex-sub-float v c)))
                (let ((r 0))
                  (let ((g 0))
                    (let ((b 0))
                      (if (dex-if-ltz (dex-cmpg-float h (dex-int-to-float 60)))
                        (progn (setq r c) (setq g x) (setq b (dex-int-to-float 0)))
                        (if (dex-if-ltz (dex-cmpg-float h (dex-int-to-float 120)))
                          (progn (setq r x) (setq g c) (setq b (dex-int-to-float 0)))
                          (if (dex-if-ltz (dex-cmpg-float h (dex-int-to-float 180)))
                            (progn (setq r (dex-int-to-float 0)) (setq g c) (setq b x))
                            (if (dex-if-ltz (dex-cmpg-float h (dex-int-to-float 240)))
                              (progn (setq r (dex-int-to-float 0)) (setq g x) (setq b c))
                              (if (dex-if-ltz (dex-cmpg-float h (dex-int-to-float 300)))
                                (progn (setq r x) (setq g (dex-int-to-float 0)) (setq b c))
                                (progn (setq r c) (setq g (dex-int-to-float 0)) (setq b x)))))))
                      (java-return (dex-invoke-static :self "argb" "(IIII)I" alpha
                                     (dex-invoke-static "~Math;" "round" "(F)I"
                                       (dex-mul-float (dex-add-float r m) (dex-int-to-float 255)))
                                     (dex-invoke-static "~Math;" "round" "(F)I"
                                       (dex-mul-float (dex-add-float g m) (dex-int-to-float 255)))
                                     (dex-invoke-static "~Math;" "round" "(F)I"
                                       (dex-mul-float (dex-add-float b m) (dex-int-to-float 255)))))))))))))))
  (:method "parseColor" "(~String;)I" (s) (:public :static)
    (when (dex-if-eq (dex-invoke-virtual s "~String;" "charAt" "(I)C" 0) 35)
      (let ((c (dex-invoke-static "~Long;" "parseLong" "(~String;I)J"
                 (dex-invoke-virtual s "~String;" "substring" "(I)~String;" 1) 16)))
        (if (dex-if-eq (dex-invoke-virtual s "~String;" "length" "()I") 7)
          (setq c (dex-or-long c 4278190080))
          (when (dex-if-ne (dex-invoke-virtual s "~String;" "length" "()I") 9)
            (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "Unknown color")))))
        (java-return (dex-long-to-int c))))
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual s "~String;" "toLowerCase" "(~Locale;)~String;"
                         (dex-sget-object "~Locale;" "ROOT" "~Locale;"))))
        (tagbody
          (dex-string-switch %switch-2 (("black") case-3) (("darkgray") case-4) (("gray") case-5)
            (("lightgray") case-6) (("white") case-7) (("red") case-8) (("green") case-9) (("blue") case-10)
            (("yellow") case-11) (("cyan") case-12) (("magenta") case-13) (:default case-14))
          case-3
          (java-return (java-sget "BLACK"))
          case-4
          (java-return (java-sget "DKGRAY"))
          case-5
          (java-return (java-sget "GRAY"))
          case-6
          (java-return (java-sget "LTGRAY"))
          case-7
          (java-return (java-sget "WHITE"))
          case-8
          (java-return (java-sget "RED"))
          case-9
          (java-return (java-sget "GREEN"))
          case-10
          (java-return (java-sget "BLUE"))
          case-11
          (java-return (java-sget "YELLOW"))
          case-12
          (java-return (java-sget "CYAN"))
          case-13
          (java-return (java-sget "MAGENTA"))
          case-14
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "Unknown color"))))))))
(java-class "~ColorFilter;"
  (:super "~Object;" :access (:public) :source t)
  (:field "kind" "I")
  (:field "color" "I")
  (:field "mode" "~BlendMode;")
  (:field "matrix" "[F")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mode" (dex-sget-object "~BlendMode;" "SRC_IN" "~BlendMode;"))))
(java-class "~ColorMatrix;"
  (:super "~Object;" :access (:public) :source t)
  (:field "array" "[F" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "array" (dex-new-array "[F" 20))
    (java-self "reset" this))
  (:method "<init>" "([F)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "array" (dex-new-array "[F" 20))
    (dex-invoke-virtual this :self "set" "([F)V" src))
  (:method "<init>" "(~ColorMatrix;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "array" (dex-new-array "[F" 20))
    (dex-invoke-virtual this :self "set" "([F)V" (dex-iget-object src :self "array" "[F")))
  (:get "getArray" "array" (:public :final))
  (:method "reset" "()V" () (:public)
    (dex-invoke-static "~Arrays;" "fill" "([FF)V" (java-field "array") (dex-int-to-float 0))
    (let* ((%array-1 (java-field "array")) (%index-2 0))
      (dex-aput %array-1 %index-2
        (let* ((%array-9 (java-field "array")) (%index-10 6))
          (let ((%value-11 (let* ((%array-6 (java-field "array")) (%index-7 12))
                             (let ((%value-8 (let* ((%array-3 (java-field "array")) (%index-4 18))
                                               (let ((%value-5 (dex-int-to-float 1)))
                                                 (dex-aput %array-3 %index-4 %value-5)
                                                 %value-5))))
                               (dex-aput %array-6 %index-7 %value-8)
                               %value-8))))
            (dex-aput %array-9 %index-10 %value-11)
            %value-11)))))
  (:method "set" "(~ColorMatrix;)V" (src) (:public)
    (dex-invoke-virtual this :self "set" "([F)V" (dex-iget-object src :self "array" "[F")))
  (:method "set" "([F)V" (src) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" src 0 (java-field "array") 0 20))
  (:method "setScale" "(FFFF)V" (r g b a) (:public)
    (dex-invoke-static "~Arrays;" "fill" "([FF)V" (java-field "array") (dex-int-to-float 0))
    (let* ((%array-1 (java-field "array")) (%index-2 0)) (dex-aput %array-1 %index-2 r))
    (let* ((%array-3 (java-field "array")) (%index-4 6)) (dex-aput %array-3 %index-4 g))
    (let* ((%array-5 (java-field "array")) (%index-6 12)) (dex-aput %array-5 %index-6 b))
    (let* ((%array-7 (java-field "array")) (%index-8 18)) (dex-aput %array-7 %index-8 a)))
  (:method "setSaturation" "(F)V" (sat) (:public)
    (java-self "reset" this)
    (let ((i (dex-sub-float (dex-int-to-float 1) sat)))
      (let ((r (dex-mul-float (dex-const-float #x3E5A1CAC) i)))
        (let ((g (dex-mul-float (dex-const-float #x3F370A3D) i)))
          (let ((b (dex-mul-float (dex-const-float #x3D9374BC) i)))
            (let* ((%array-1 (java-field "array")) (%index-2 0))
              (dex-aput %array-1 %index-2 (dex-add-float r sat)))
            (let* ((%array-3 (java-field "array")) (%index-4 1)) (dex-aput %array-3 %index-4 g))
            (let* ((%array-5 (java-field "array")) (%index-6 2)) (dex-aput %array-5 %index-6 b))
            (let* ((%array-7 (java-field "array")) (%index-8 5)) (dex-aput %array-7 %index-8 r))
            (let* ((%array-9 (java-field "array")) (%index-10 6))
              (dex-aput %array-9 %index-10 (dex-add-float g sat)))
            (let* ((%array-11 (java-field "array")) (%index-12 7)) (dex-aput %array-11 %index-12 b))
            (let* ((%array-13 (java-field "array")) (%index-14 10)) (dex-aput %array-13 %index-14 r))
            (let* ((%array-15 (java-field "array")) (%index-16 11)) (dex-aput %array-15 %index-16 g))
            (let* ((%array-17 (java-field "array")) (%index-18 12))
              (dex-aput %array-17 %index-18 (dex-add-float b sat))))))))
  (:method "setConcat" "(~ColorMatrix;~ColorMatrix;)V" (a b) (:public)
    (let ((t% (dex-new-array "[F" 20)))
      (let* ((j 0))
        (java-loop ((dex-if-lt j 20) (setq j (dex-add-int j 5)))
          (let* ((i 0))
            (java-loop ((dex-if-lt i 4) (setq i (dex-add-int i 1)))
              (let* ((%array-5 t%) (%index-6 (dex-add-int j i)))
                (dex-aput %array-5 %index-6
                  (dex-add-float
                    (dex-add-float
                      (dex-add-float
                        (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") j)
                          (dex-aget (dex-iget-object b :self "array" "[F") i))
                        (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j 1))
                          (dex-aget (dex-iget-object b :self "array" "[F") (dex-add-int i 5))))
                      (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j 2))
                        (dex-aget (dex-iget-object b :self "array" "[F") (dex-add-int i 10))))
                    (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j 3))
                      (dex-aget (dex-iget-object b :self "array" "[F") (dex-add-int i 15))))))))))
      (let* ((j-2 0))
        (java-loop ((dex-if-lt j-2 20) (setq j-2 (dex-add-int j-2 5)))
          (let* ((%array-10 t%) (%index-11 (dex-add-int j-2 4)))
            (dex-aput %array-10 %index-11
              (dex-add-float
                (dex-add-float
                  (dex-add-float
                    (dex-add-float
                      (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") j-2)
                        (dex-aget (dex-iget-object b :self "array" "[F") 4))
                      (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j-2 1))
                        (dex-aget (dex-iget-object b :self "array" "[F") 9)))
                    (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j-2 2))
                      (dex-aget (dex-iget-object b :self "array" "[F") 14)))
                  (dex-mul-float (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j-2 3))
                    (dex-aget (dex-iget-object b :self "array" "[F") 19)))
                (dex-aget (dex-iget-object a :self "array" "[F") (dex-add-int j-2 4)))))))
      (dex-invoke-virtual this :self "set" "([F)V" t%)))
  (:method "preConcat" "(~ColorMatrix;)V" (pre) (:public) (java-self "setConcat" this this pre))
  (:method "postConcat" "(~ColorMatrix;)V" (post) (:public) (java-self "setConcat" this post this)))
(java-class "Landroid/graphics/ColorMatrixColorFilter;"
  (:super "~ColorFilter;" :access (:public) :source t)
  (:method "<init>" "([F)V" (array) (:public :constructor)
    (dex-invoke-direct this "~ColorFilter;" "<init>" "()V")
    (dex-iput this "~ColorFilter;" "kind" "I" 2)
    (dex-iput-object this "~ColorFilter;" "matrix" "[F"
      (dex-check-cast "[F" (dex-invoke-virtual array "[F" "clone" "()~Object;"))))
  (:method "<init>" "(~ColorMatrix;)V" (m) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "([F)V" (dex-invoke-virtual m "~ColorMatrix;" "getArray" "()[F")))
  (:method "getColorMatrix" "(~ColorMatrix;)V" (out) (:public)
    (dex-invoke-virtual out "~ColorMatrix;" "set" "([F)V" (dex-iget-object this "~ColorFilter;" "matrix" "[F"))))
(java-class "~ColorSpace;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:fields "[F" (:public :static :final) "ILLUMINANT_D50" "ILLUMINANT_D65")
  (:field "NAMED" "[~ColorSpace$Rgb;" (:private :static :final))
  (:field "name" "~String;" (:private :final))
  (:field "id" "I" (:private :final))
  (:method "<init>" "(~String;I)V" (name id) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "name" name)
    (java-set-field "id" id))
  (:method "get" "(~ColorSpace$Named;)~ColorSpace;" (name) (:public :static)
    (let ((%monitor-1 (java-sget "NAMED")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let ((i (dex-invoke-virtual name "~ColorSpace$Named;" "ordinal" "()I")))
          (when (dex-if-eqz (dex-aget-object (java-sget "NAMED") i))
            (let* ((%array-2 (java-sget "NAMED")) (%index-3 i))
              (dex-aput-object %array-2 %index-3
                (java-new "~ColorSpace$Rgb;" "(~String;I[F[F~ColorSpace$Rgb$TransferParameters;)V"
                  (dex-invoke-virtual name "~ColorSpace$Named;" "name" "()~String;") i
                  (java-array "[F" (dex-const-float #x3F23D70A) (dex-const-float #x3EA8F5C3)
                    (dex-const-float #x3E99999A) (dex-const-float #x3F19999A) (dex-const-float #x3E19999A)
                    (dex-const-float #x3D75C28F)) (java-sget "ILLUMINANT_D65")
                  (java-new "~ColorSpace$Rgb$TransferParameters;" "(DDDDD)V"
                    (dex-div-double (dex-int-to-double 1) (dex-const-double #x3FF0E147AE147AE1))
                    (dex-div-double (dex-const-double #x3FAC28F5C28F5C29)
                      (dex-const-double #x3FF0E147AE147AE1))
                    (dex-div-double (dex-int-to-double 1) (dex-const-double #x4029D70A3D70A3D7))
                    (dex-const-double #x3FA4B5DCC63F1412) (dex-const-double #x4003333333333333))))))
          (java-return (dex-aget-object (java-sget "NAMED") i)))
        (dex-monitor-exit %monitor-1))))
  (:method "match" "([F~ColorSpace$Rgb$TransferParameters;)~ColorSpace;" (to-xyzd50 function)
      (:public :static)
    (java-return (java-static "get" (dex-sget-object "~ColorSpace$Named;" "SRGB" "~ColorSpace$Named;"))))
  (:method "adapt" "(~ColorSpace;[F)~ColorSpace;" (color-space white-point) (:public :static)
    (java-return color-space))
  (:get "getName" "name")
  (:get "getId" "id")
  (:method "getModel" "()~ColorSpace$Model;" () (:public)
    (java-return (dex-sget-object "~ColorSpace$Model;" "RGB" "~ColorSpace$Model;")))
  (:method "getComponentCount" "()I" () (:public) (java-return 3))
  (:method "isWideGamut" "()Z" () (:public) (java-return 0))
  (:method "isSrgb" "()Z" () (:public) (java-return (b2i (dex-if-eqz (java-field "id")))))
  (:method "getMinValue" "(I)F" (component) (:public :abstract))
  (:method "getMaxValue" "(I)F" (component) (:public :abstract))
  (:method "toXyz" "(FFF)[F" (r g b) (:public) (java-return (java-array "[F" r g b)))
  (:method "toXyz" "([F)[F" (v) (:public :abstract))
  (:method "fromXyz" "(FFF)[F" (x y z) (:public) (java-return (java-array "[F" x y z)))
  (:method "fromXyz" "([F)[F" (v) (:public :abstract))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string ("~String;" (java-field "name")) " (id=" ("I" (java-field "id")) ")")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "ILLUMINANT_D50" (java-array "[F" (dex-const-float #x3EB1001D) (dex-const-float #x3EB7928E)))
    (java-sput "ILLUMINANT_D65" (java-array "[F" (dex-const-float #x3EA01B86) (dex-const-float #x3EA8754F)))
    (java-sput "NAMED" (dex-new-array "[~ColorSpace$Rgb;"
                         (dex-array-length (dex-invoke-static "~ColorSpace$Named;" "values"
                                             "()[~ColorSpace$Named;"))))))
(java-class "~ColorSpace$Named;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~ColorSpace;")
  (:enums "SRGB" "LINEAR_SRGB" "EXTENDED_SRGB" "LINEAR_EXTENDED_SRGB" "BT709" "BT2020" "DCI_P3" "DISPLAY_P3"
    "NTSC_1953" "SMPTE_C" "ADOBE_RGB" "PRO_PHOTO_RGB" "ACES" "ACESCG" "CIE_XYZ" "CIE_LAB" "BT2020_HLG"
    "BT2020_PQ" "OK_LAB")
  (:field "$VALUES" "[~ColorSpace$Named;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "SRGB" :self (java-new :self "(~String;I)V" (dex-const-string "SRGB") 0))
    (dex-sput-object :self "LINEAR_SRGB"
      :self (java-new :self "(~String;I)V" (dex-const-string "LINEAR_SRGB") 1))
    (dex-sput-object :self "EXTENDED_SRGB"
      :self (java-new :self "(~String;I)V" (dex-const-string "EXTENDED_SRGB") 2))
    (dex-sput-object :self "LINEAR_EXTENDED_SRGB"
      :self (java-new :self "(~String;I)V" (dex-const-string "LINEAR_EXTENDED_SRGB") 3))
    (dex-sput-object :self "BT709" :self (java-new :self "(~String;I)V" (dex-const-string "BT709") 4))
    (dex-sput-object :self "BT2020" :self (java-new :self "(~String;I)V" (dex-const-string "BT2020") 5))
    (dex-sput-object :self "DCI_P3" :self (java-new :self "(~String;I)V" (dex-const-string "DCI_P3") 6))
    (dex-sput-object :self "DISPLAY_P3"
      :self (java-new :self "(~String;I)V" (dex-const-string "DISPLAY_P3") 7))
    (dex-sput-object :self "NTSC_1953" :self (java-new :self "(~String;I)V" (dex-const-string "NTSC_1953") 8))
    (dex-sput-object :self "SMPTE_C" :self (java-new :self "(~String;I)V" (dex-const-string "SMPTE_C") 9))
    (dex-sput-object :self "ADOBE_RGB" :self (java-new :self "(~String;I)V" (dex-const-string "ADOBE_RGB") 10))
    (dex-sput-object :self "PRO_PHOTO_RGB"
      :self (java-new :self "(~String;I)V" (dex-const-string "PRO_PHOTO_RGB") 11))
    (dex-sput-object :self "ACES" :self (java-new :self "(~String;I)V" (dex-const-string "ACES") 12))
    (dex-sput-object :self "ACESCG" :self (java-new :self "(~String;I)V" (dex-const-string "ACESCG") 13))
    (dex-sput-object :self "CIE_XYZ" :self (java-new :self "(~String;I)V" (dex-const-string "CIE_XYZ") 14))
    (dex-sput-object :self "CIE_LAB" :self (java-new :self "(~String;I)V" (dex-const-string "CIE_LAB") 15))
    (dex-sput-object :self "BT2020_HLG"
      :self (java-new :self "(~String;I)V" (dex-const-string "BT2020_HLG") 16))
    (dex-sput-object :self "BT2020_PQ" :self (java-new :self "(~String;I)V" (dex-const-string "BT2020_PQ") 17))
    (dex-sput-object :self "OK_LAB" :self (java-new :self "(~String;I)V" (dex-const-string "OK_LAB") 18))
    (let ((%values (dex-new-array "[~ColorSpace$Named;" 19)))
      (dex-aput-object %values 0 (dex-sget-object :self "SRGB" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "LINEAR_SRGB" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "EXTENDED_SRGB" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "LINEAR_EXTENDED_SRGB" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "BT709" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "BT2020" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "DCI_P3" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "DISPLAY_P3" :self))
      (dex-aput-object %values 8 (dex-sget-object :self "NTSC_1953" :self))
      (dex-aput-object %values 9 (dex-sget-object :self "SMPTE_C" :self))
      (dex-aput-object %values 10 (dex-sget-object :self "ADOBE_RGB" :self))
      (dex-aput-object %values 11 (dex-sget-object :self "PRO_PHOTO_RGB" :self))
      (dex-aput-object %values 12 (dex-sget-object :self "ACES" :self))
      (dex-aput-object %values 13 (dex-sget-object :self "ACESCG" :self))
      (dex-aput-object %values 14 (dex-sget-object :self "CIE_XYZ" :self))
      (dex-aput-object %values 15 (dex-sget-object :self "CIE_LAB" :self))
      (dex-aput-object %values 16 (dex-sget-object :self "BT2020_HLG" :self))
      (dex-aput-object %values 17 (dex-sget-object :self "BT2020_PQ" :self))
      (dex-aput-object %values 18 (dex-sget-object :self "OK_LAB" :self))
      (java-sput "$VALUES" %values))))
(java-class "~ColorSpace$Model;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~ColorSpace;")
  (:enums "RGB" "XYZ" "LAB" "CMYK")
  (:field "count" "I" (:private :final))
  (:field "$VALUES" "[~ColorSpace$Model;" (:private :static :final :synthetic))
  (:method "<init>" "(~String;II)V" (%name %ordinal count) (:private :constructor)
    (dex-invoke-direct this "~Enum;" "<init>" "(~String;I)V" %name %ordinal)
    (java-set-field "count" count))
  (:get "getComponentCount" "count")
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "RGB" :self (java-new :self "(~String;II)V" (dex-const-string "RGB") 0 3))
    (dex-sput-object :self "XYZ" :self (java-new :self "(~String;II)V" (dex-const-string "XYZ") 1 3))
    (dex-sput-object :self "LAB" :self (java-new :self "(~String;II)V" (dex-const-string "LAB") 2 3))
    (dex-sput-object :self "CMYK" :self (java-new :self "(~String;II)V" (dex-const-string "CMYK") 3 4))
    (let ((%values (dex-new-array "[~ColorSpace$Model;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "RGB" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "XYZ" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "LAB" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "CMYK" :self))
      (java-sput "$VALUES" %values))))
(java-class "~ColorSpace$RenderIntent;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~ColorSpace;")
  (:enums "PERCEPTUAL" "RELATIVE" "SATURATION" "ABSOLUTE")
  (:field "$VALUES" "[~ColorSpace$RenderIntent;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "PERCEPTUAL"
      :self (java-new :self "(~String;I)V" (dex-const-string "PERCEPTUAL") 0))
    (dex-sput-object :self "RELATIVE" :self (java-new :self "(~String;I)V" (dex-const-string "RELATIVE") 1))
    (dex-sput-object :self "SATURATION"
      :self (java-new :self "(~String;I)V" (dex-const-string "SATURATION") 2))
    (dex-sput-object :self "ABSOLUTE" :self (java-new :self "(~String;I)V" (dex-const-string "ABSOLUTE") 3))
    (let ((%values (dex-new-array "[~ColorSpace$RenderIntent;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "PERCEPTUAL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "RELATIVE" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "SATURATION" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "ABSOLUTE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~ColorSpace$Rgb;"
  (:super "~ColorSpace;" :access (:public :static) :source t :outer "~ColorSpace;")
  (:fields "[F" (:private :final) "primaries" "whitePoint")
  (:field "transfer" "~ColorSpace$Rgb$TransferParameters;" (:private :final))
  (:method "<init>" "(~String;I[F[F~ColorSpace$Rgb$TransferParameters;)V"
      (name id primaries white-point transfer) (:constructor)
    (dex-invoke-direct this "~ColorSpace;" "<init>" "(~String;I)V" name id)
    (java-set-field "primaries" primaries)
    (java-set-field "whitePoint" white-point)
    (java-set-field "transfer" transfer))
  (:method "<init>" "(~String;[F[F~ColorSpace$Rgb$TransferParameters;)V" (name primaries white-point function)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;I[F[F~ColorSpace$Rgb$TransferParameters;)V" name -1
      primaries white-point function))
  (:method "<init>" "(~String;[F~ColorSpace$Rgb$TransferParameters;)V" (name to-xyz function)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;I[F[F~ColorSpace$Rgb$TransferParameters;)V" name -1
      (dex-new-array "[F" 6) (dex-sget-object "~ColorSpace;" "ILLUMINANT_D65" "[F") function))
  (:method "<init>" "(~String;[F[F~DoubleUnaryOperator;~DoubleUnaryOperator;FF)V"
      (name primaries white-point oetf eotf min max) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;I[F[F~ColorSpace$Rgb$TransferParameters;)V" name -1
      primaries white-point 0))
  (:method "getPrimaries" "()[F" () (:public)
    (java-return (dex-check-cast "[F" (dex-invoke-virtual (java-field "primaries") "[F" "clone" "()~Object;"))))
  (:method "getWhitePoint" "()[F" () (:public)
    (java-return (dex-check-cast "[F" (dex-invoke-virtual (java-field "whitePoint") "[F" "clone" "()~Object;"))))
  (:get "getTransferParameters" "transfer")
  (:method "getOetf" "()~DoubleUnaryOperator;" () (:public)
    (let ((t% (java-field "transfer")))
      (when (dex-if-eqz t%)
        (java-return (dex-invoke-custom "~DoubleUnaryOperator;" "applyAsDouble" "(D)D"
                       (:invoke-static :self "lambda$getOetf$0" "(D)D"))))
      (java-return (dex-invoke-custom "~DoubleUnaryOperator;" "applyAsDouble" "(D)D"
                     (:invoke-static :self "lambda$getOetf$1" "(~ColorSpace$Rgb$TransferParameters;D)D") t%))))
  (:method "getEotf" "()~DoubleUnaryOperator;" () (:public)
    (let ((t% (java-field "transfer")))
      (when (dex-if-eqz t%)
        (java-return (dex-invoke-custom "~DoubleUnaryOperator;" "applyAsDouble" "(D)D"
                       (:invoke-static :self "lambda$getEotf$2" "(D)D"))))
      (java-return (dex-invoke-custom "~DoubleUnaryOperator;" "applyAsDouble" "(D)D"
                     (:invoke-static :self "lambda$getEotf$3" "(~ColorSpace$Rgb$TransferParameters;D)D") t%))))
  (:method "getTransform" "()[F" () (:public)
    (java-return (java-array "[F" (dex-const-float #x3ED32618) (dex-const-float #x3E59B3D0)
                   (dex-const-float #x3C9E1B09) (dex-const-float #x3EB71759) (dex-const-float #x3F371759)
                   (dex-const-float #x3DF41F21) (dex-const-float #x3E38D4FE) (dex-const-float #x3D93DD98)
                   (dex-const-float #x3F7353F8))))
  (:method "getInverseTransform" "()[F" () (:public)
    (java-return (java-array "[F" (dex-const-float #x404F65FE) (dex-neg-float (dex-const-float #x3F7809D5))
                   (dex-const-float #x3D6425AF) (dex-neg-float (dex-const-float #x3FC4C2F8))
                   (dex-const-float #x3FF01A37) (dex-neg-float (dex-const-float #x3E50E560))
                   (dex-neg-float (dex-const-float #x3EFF4880)) (dex-const-float #x3D29FBE7)
                   (dex-const-float #x3F874BC7))))
  (:method "getMinValue" "(I)F" (component) (:public) (java-return (dex-int-to-float 0)))
  (:method "getMaxValue" "(I)F" (component) (:public) (java-return (dex-int-to-float 1)))
  (:method "toXyz" "([F)[F" (v) (:public) (java-return v))
  (:method "fromXyz" "([F)[F" (v) (:public) (java-return v))
  (:method "lambda$getOetf$0" "(D)D" (x) (:private :static :synthetic)
    (java-return (if (dex-if-lez (dex-cmpg-double x (dex-const-double #x3F69A5C37387B719)))
                   (dex-mul-double x (dex-const-double #x4029D70A3D70A3D7))
                   (dex-sub-double
                     (dex-mul-double (dex-const-double #x3FF0E147AE147AE1)
                       (dex-invoke-static "~Math;" "pow" "(DD)D" x
                         (dex-div-double (dex-int-to-double 1) (dex-const-double #x4003333333333333))))
                     (dex-const-double #x3FAC28F5C28F5C29)))))
  (:method "lambda$getOetf$1" "(~ColorSpace$Rgb$TransferParameters;D)D" (t% x) (:private :static :synthetic)
    (java-return (if (dex-if-gez (dex-cmpl-double x (dex-mul-double
                                                      (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;"
                                                        "d" "D") (dex-iget-wide t%
                                                                   "~ColorSpace$Rgb$TransferParameters;" "c"
                                                                   "D"))))
                   (dex-div-double
                     (dex-sub-double
                       (dex-invoke-static "~Math;" "pow" "(DD)D"
                         (dex-sub-double x (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "e" "D"))
                         (dex-div-double (dex-int-to-double 1)
                           (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "g" "D")))
                       (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "b" "D"))
                     (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "a" "D"))
                   (dex-div-double
                     (dex-sub-double x (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "f" "D"))
                     (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "c" "D")))))
  (:method "lambda$getEotf$2" "(D)D" (x) (:private :static :synthetic)
    (java-return (if (dex-if-lez (dex-cmpg-double x (dex-const-double #x3FA4B5DCC63F1412)))
                   (dex-div-double x (dex-const-double #x4029D70A3D70A3D7))
                   (dex-invoke-static "~Math;" "pow" "(DD)D"
                     (dex-div-double (dex-add-double x (dex-const-double #x3FAC28F5C28F5C29))
                       (dex-const-double #x3FF0E147AE147AE1)) (dex-const-double #x4003333333333333)))))
  (:method "lambda$getEotf$3" "(~ColorSpace$Rgb$TransferParameters;D)D" (t% x) (:private :static :synthetic)
    (java-return (if (dex-if-gez (dex-cmpl-double x (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;"
                                                      "d" "D")))
                   (dex-add-double
                     (dex-invoke-static "~Math;" "pow" "(DD)D"
                       (dex-add-double
                         (dex-mul-double (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "a" "D") x)
                         (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "b" "D"))
                       (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "g" "D"))
                     (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "e" "D"))
                   (dex-add-double
                     (dex-mul-double (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "c" "D") x)
                     (dex-iget-wide t% "~ColorSpace$Rgb$TransferParameters;" "f" "D"))))))
(java-class "~ColorSpace$Rgb$TransferParameters;"
  (:super "~Object;" :access (:public :static) :source t :outer "~ColorSpace$Rgb;")
  (:fields "D" (:public :final) "a" "b" "c" "d" "e" "f" "g")
  (:method "<init>" "(DDDDD)V" (a b c d g) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(DDDDDDD)V" a b c d (dex-int-to-double 0) (dex-int-to-double 0) g))
  (:method "<init>" "(DDDDDDD)V" (a b c d e f g) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "a" a)
    (java-set-field "b" b)
    (java-set-field "c" c)
    (java-set-field "d" d)
    (java-set-field "e" e)
    (java-set-field "f" f)
    (java-set-field "g" g)))
(java-class "~DashPathEffect;"
  (:super "~PathEffect;" :access (:public) :source t)
  (:method "<init>" "([FF)V" (intervals phase) (:public :constructor)
    (dex-invoke-direct this "~PathEffect;" "<init>" "()V")
    (when (or
            (dex-if-lt (dex-array-length intervals) 2)
            (dex-if-nez (dex-and-int (dex-array-length intervals) 1)))
      (dex-throw (java-new "~ArrayIndexOutOfBoundsException;" "()V")))
    (dex-iput-object this "~PathEffect;" "intervals" "[F"
      (dex-check-cast "[F" (dex-invoke-virtual intervals "[F" "clone" "()~Object;")))
    (dex-iput this "~PathEffect;" "phase" "F" phase)))
(java-class "~DrawFilter;" (:super "~Object;" :access (:public) :source t) (:super-init "()V" ()))
(java-class "~ImageDecoder;"
  (:super "~Object;" :interfaces ("Ljava/lang/AutoCloseable;") :access (:public :final) :source t)
  (:consts ("ALLOCATOR_DEFAULT" 0) ("ALLOCATOR_SOFTWARE" 1) ("ALLOCATOR_SHARED_MEMORY" 2)
    ("ALLOCATOR_HARDWARE" 3) ("MEMORY_POLICY_DEFAULT" 1) ("MEMORY_POLICY_LOW_RAM" 0))
  (:fields "I" (:private) "targetWidth" "targetHeight" "sampleSize" "allocator")
  (:field "mutable" "Z" (:private))
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "sampleSize" 1)
    (java-set-field "allocator" (java-sget "ALLOCATOR_DEFAULT")))
  (:method "createSource" "(~ContentResolver;~Uri;)~ImageDecoder$Source;" (cr uri) (:public :static)
    (java-return (java-new "~ImageDecoder$1;" "(~ContentResolver;~Uri;)V" cr uri)))
  (:method "createSource" "(~Resources;I)~ImageDecoder$Source;" (res res-id) (:public :static)
    (java-return (java-new "~ImageDecoder$2;" "(~Resources;I)V" res res-id)))
  (:method "createSource" "(~File;)~ImageDecoder$Source;" (file) (:public :static)
    (java-return (java-new "~ImageDecoder$3;" "(~File;)V" file)))
  (:method "createSource" "([B)~ImageDecoder$Source;" (data) (:public :static)
    (java-return (dex-invoke-static :self "createSource" "([BII)~ImageDecoder$Source;" data 0
                   (dex-array-length data))))
  (:method "createSource" "([BII)~ImageDecoder$Source;" (data offset length) (:public :static)
    (java-return (java-new "~ImageDecoder$4;" "([BII)V" data offset length)))
  (:method "setTargetSize" "(II)V" (width height) (:public)
    (when (or (dex-if-lez width) (dex-if-lez height))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Dimensions must be positive! provided (" ("I" width) ", " ("I" height) ")"))))
    (java-set-field "targetWidth" width)
    (java-set-field "targetHeight" height))
  (:method "setTargetSampleSize" "(I)V" (sample-size) (:public)
    (java-set-field "sampleSize" (dex-invoke-static "~Math;" "max" "(II)I" 1 sample-size)))
  (:set "setAllocator" "allocator" allocator)
  (:get "getAllocator" "allocator")
  (:set "setMutableRequired" "mutable" mutable)
  (:get "isMutableRequired" "mutable")
  (:method "close" "()V" () (:public))
  (:method "decodeBitmap" "(~ImageDecoder$Source;)~Bitmap;" (src) (:public :static)
    (java-return (dex-invoke-static :self "decodeBitmap"
                   "(~ImageDecoder$Source;~ImageDecoder$OnHeaderDecodedListener;)~Bitmap;" src 0)))
  (:method "decodeBitmap" "(~ImageDecoder$Source;~ImageDecoder$OnHeaderDecodedListener;)~Bitmap;"
      (src listener) (:public :static)
    (let ((data 0))
      (dex-try-with ((in (dex-invoke-virtual src "~ImageDecoder$Source;" "open" "()~InputStream;")))
        (progn
          (when (dex-if-eqz in)
            (dex-throw (java-new "~IOException;" "(~String;)V"
                         (dex-const-string "ImageDecoder: no data in the source"))))
          (setq data (dex-invoke-virtual in "~InputStream;" "readAllBytes" "()[B"))))
      (let ((opts (java-new "~BitmapFactory$Options;" "()V")))
        (dex-iput-boolean opts "~BitmapFactory$Options;" "inJustDecodeBounds" "Z" 1)
        (dex-invoke-static "~BitmapFactory;" "decodeByteArray" "([BII~BitmapFactory$Options;)~Bitmap;" data 0
          (dex-array-length data) opts)
        (when (dex-if-lez (dex-iget opts "~BitmapFactory$Options;" "outWidth" "I"))
          (dex-throw (java-new "~IOException;" "(~String;)V"
                       (dex-const-string "ImageDecoder: the image format is not supported"))))
        (let ((decoder (java-new :self "()V")))
          (when (dex-if-nez listener)
            (dex-invoke-interface listener "~ImageDecoder$OnHeaderDecodedListener;" "onHeaderDecoded"
              "(~ImageDecoder;~ImageDecoder$ImageInfo;~ImageDecoder$Source;)V" decoder
              (java-new "~ImageDecoder$ImageInfo;" "(~Size;~String;)V"
                (java-new "~Size;" "(II)V" (dex-iget opts "~BitmapFactory$Options;" "outWidth" "I")
                  (dex-iget opts "~BitmapFactory$Options;" "outHeight" "I"))
                (dex-iget-object opts "~BitmapFactory$Options;" "outMimeType" "~String;")) src))
          (let ((width (dex-iget opts "~BitmapFactory$Options;" "outWidth" "I")))
            (let ((height (dex-iget opts "~BitmapFactory$Options;" "outHeight" "I")))
              (dex-iput-boolean opts "~BitmapFactory$Options;" "inJustDecodeBounds" "Z" 0)
              (dex-iput opts "~BitmapFactory$Options;" "inSampleSize" "I"
                (dex-iget decoder :self "sampleSize" "I"))
              (dex-iput-boolean opts "~BitmapFactory$Options;" "inMutable" "Z"
                (dex-iget-boolean decoder :self "mutable" "Z"))
              (dex-iput-boolean opts "~BitmapFactory$Options;" "inScaled" "Z" 0)
              (let ((b (dex-invoke-static "~BitmapFactory;" "decodeByteArray"
                         "([BII~BitmapFactory$Options;)~Bitmap;" data 0 (dex-array-length data) opts)))
                (when (dex-if-eqz b)
                  (dex-throw (java-new "~IOException;" "(~String;)V"
                               (dex-const-string "ImageDecoder: the image could not be decoded"))))
                (if (and
                      (dex-if-gtz (dex-iget decoder :self "targetWidth" "I"))
                      (or
                        (dex-if-ne (dex-invoke-virtual b "~Bitmap;" "getWidth" "()I")
                          (dex-iget decoder :self "targetWidth" "I"))
                        (dex-if-ne (dex-invoke-virtual b "~Bitmap;" "getHeight" "()I")
                          (dex-iget decoder :self "targetHeight" "I"))))
                  (setq b (dex-invoke-static "~Bitmap;" "createScaledBitmap" "(~Bitmap;IIZ)~Bitmap;" b
                            (dex-iget decoder :self "targetWidth" "I")
                            (dex-iget decoder :self "targetHeight" "I") 1))
                  (when (and
                          (dex-if-eqz (dex-iget decoder :self "targetWidth" "I"))
                          (dex-if-gt (dex-iget decoder :self "sampleSize" "I") 1))
                    (setq b (dex-invoke-static "~Bitmap;" "createScaledBitmap" "(~Bitmap;IIZ)~Bitmap;" b
                              (dex-invoke-static "~Math;" "max" "(II)I" 1
                                (dex-div-int width (dex-iget decoder :self "sampleSize" "I")))
                              (dex-invoke-static "~Math;" "max" "(II)I" 1
                                (dex-div-int height (dex-iget decoder :self "sampleSize" "I"))) 1))))
                (java-return b))))))))
  (:method "decodeDrawable" "(~ImageDecoder$Source;)~Drawable;" (src) (:public :static)
    (java-return (dex-invoke-static :self "decodeDrawable"
                   "(~ImageDecoder$Source;~ImageDecoder$OnHeaderDecodedListener;)~Drawable;" src 0)))
  (:method "decodeDrawable" "(~ImageDecoder$Source;~ImageDecoder$OnHeaderDecodedListener;)~Drawable;"
      (src listener) (:public :static)
    (java-return (java-new "~BitmapDrawable;" "(~Resources;~Bitmap;)V"
                   (dex-invoke-virtual src "~ImageDecoder$Source;" "resources" "()~Resources;")
                   (dex-invoke-static :self "decodeBitmap"
                     "(~ImageDecoder$Source;~ImageDecoder$OnHeaderDecodedListener;)~Bitmap;" src listener)))))
(java-class "~ImageDecoder$Source;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~ImageDecoder;")
  (:super-init "()V" () (:constructor))
  (:method "open" "()~InputStream;" () (:abstract))
  (:method "resources" "()~Resources;" () () (java-return 0)))
(java-class "~ImageDecoder$ImageInfo;"
  (:super "~Object;" :access (:public :static) :source t :outer "~ImageDecoder;")
  (:field "size" "~Size;" (:private :final))
  (:field "mimeType" "~String;" (:private :final))
  (:method "<init>" "(~Size;~String;)V" (size mime-type) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "size" size)
    (java-set-field "mimeType" mime-type))
  (:get "getSize" "size")
  (:get "getMimeType" "mimeType")
  (:method "isAnimated" "()Z" () (:public) (java-return 0))
  (:method "getColorSpace" "()~ColorSpace;" () (:public)
    (java-return (dex-invoke-static "~ColorSpace;" "get" "(~ColorSpace$Named;)~ColorSpace;"
                   (dex-sget-object "~ColorSpace$Named;" "SRGB" "~ColorSpace$Named;")))))
(java-class "~ImageDecoder$OnHeaderDecodedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~ImageDecoder;")
  (:method "onHeaderDecoded" "(~ImageDecoder;~ImageDecoder$ImageInfo;~ImageDecoder$Source;)V"
      (decoder info source) (:public :abstract)))
(java-class "~ImageDecoder$1;"
  (:super "~ImageDecoder$Source;" :source t)
  (:field "val$cr" "~ContentResolver;" (:final :synthetic))
  (:field "val$uri" "~Uri;" (:final :synthetic))
  (:method "<init>" "(~ContentResolver;~Uri;)V" (cr uri) (:constructor)
    (java-set-field "val$cr" cr)
    (java-set-field "val$uri" uri)
    (dex-invoke-direct this "~ImageDecoder$Source;" "<init>" "()V"))
  (:method "open" "()~InputStream;" () ()
    (java-return (dex-invoke-virtual (java-field "val$cr") "~ContentResolver;" "openInputStream"
                   "(~Uri;)~InputStream;" (java-field "val$uri")))))
(java-class "~ImageDecoder$2;"
  (:super "~ImageDecoder$Source;" :source t)
  (:field "val$res" "~Resources;" (:final :synthetic))
  (:field "val$resId" "I" (:final :synthetic))
  (:method "<init>" "(~Resources;I)V" (res res-id) (:constructor)
    (java-set-field "val$res" res)
    (java-set-field "val$resId" res-id)
    (dex-invoke-direct this "~ImageDecoder$Source;" "<init>" "()V"))
  (:method "open" "()~InputStream;" () ()
    (java-return (dex-invoke-virtual (java-field "val$res") "~Resources;" "openRawResource" "(I)~InputStream;"
                   (java-field "val$resId"))))
  (:get "resources" "val$res" ()))
(java-class "~ImageDecoder$3;"
  (:super "~ImageDecoder$Source;" :source t)
  (:field "val$file" "~File;" (:final :synthetic))
  (:method "<init>" "(~File;)V" (file) (:constructor)
    (java-set-field "val$file" file)
    (dex-invoke-direct this "~ImageDecoder$Source;" "<init>" "()V"))
  (:method "open" "()~InputStream;" () ()
    (java-return (java-new "~FileInputStream;" "(~File;)V" (java-field "val$file")))))
(java-class "~ImageDecoder$4;"
  (:super "~ImageDecoder$Source;" :source t)
  (:field "val$data" "[B" (:final :synthetic))
  (:fields "I" (:final :synthetic) "val$offset" "val$length")
  (:method "<init>" "([BII)V" (data offset length) (:constructor)
    (java-set-field "val$data" data)
    (java-set-field "val$offset" offset)
    (java-set-field "val$length" length)
    (dex-invoke-direct this "~ImageDecoder$Source;" "<init>" "()V"))
  (:method "open" "()~InputStream;" () ()
    (java-return (java-new "Ljava/io/ByteArrayInputStream;" "([BII)V" (java-field "val$data")
                   (java-field "val$offset") (java-field "val$length")))))
(java-class "~ImageFormat;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("UNKNOWN" 0) ("RGB_565" 4) ("YV12" 842094169) ("Y8" 538982489) ("YCBCR_P010" 54) ("YCBCR_P210" 60)
    ("NV16" 16) ("NV21" 17) ("YUY2" 20) ("JPEG" 256) ("DEPTH_JPEG" 1768253795) ("JPEG_R" 4101)
    ("HEIC" 1212500294) ("HEIC_ULTRAHDR" 4102) ("YUV_420_888" 35) ("YUV_422_888" 39) ("YUV_444_888" 40)
    ("FLEX_RGB_888" 41) ("FLEX_RGBA_8888" 42) ("RAW_SENSOR" 32) ("RAW_PRIVATE" 36) ("RAW10" 37) ("RAW12" 38)
    ("DEPTH16" 1144402265) ("DEPTH_POINT_CLOUD" 257) ("PRIVATE" 34))
  (:super-init "()V" ())
  (:method "getBitsPerPixel" "(I)I" (format) (:public :static)
    (block break-1
      (let ((%switch-2 format))
        (tagbody
          (dex-sparse-switch %switch-2 ((538982489) case-3) ((37) case-4) ((842094169) case-5) ((17) case-6)
            ((35) case-7) ((38) case-8) ((4) case-9) ((16) case-10) ((20) case-11) ((39) case-12)
            ((32) case-13) ((1144402265) case-14) ((40) case-15) ((41) case-16) ((54) case-17) ((42) case-18)
            ((60) case-19) (:default case-20))
          case-3
          (java-return 8)
          case-4
          (java-return 10)
          case-5
          case-6
          case-7
          case-8
          (java-return 12)
          case-9
          case-10
          case-11
          case-12
          case-13
          case-14
          (java-return 16)
          case-15
          case-16
          case-17
          (java-return 24)
          case-18
          case-19
          (java-return 32)
          case-20
          (java-return -1))))))
(java-class "~Insets;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:field "NONE" "~Insets;" (:public :static :final))
  (:fields "I" (:public :final) "left" "top" "right" "bottom")
  (:method "<init>" "(IIII)V" (left top right bottom) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "left" left)
    (java-set-field "top" top)
    (java-set-field "right" right)
    (java-set-field "bottom" bottom))
  (:method "of" "(IIII)~Insets;" (left top right bottom) (:public :static)
    (java-return (if (and
                       (and (and (dex-if-eqz left) (dex-if-eqz top)) (dex-if-eqz right))
                       (dex-if-eqz bottom))
                   (dex-sget-object :self "NONE" :self)
                   (java-new :self "(IIII)V" left top right bottom))))
  (:method "of" "(~Rect;)~Insets;" (r) (:public :static)
    (java-return (if (dex-if-eqz r)
                   (dex-sget-object :self "NONE" :self)
                   (dex-invoke-static :self "of" "(IIII)~Insets;" (dex-iget r "~Rect;" "left" "I")
                     (dex-iget r "~Rect;" "top" "I") (dex-iget r "~Rect;" "right" "I")
                     (dex-iget r "~Rect;" "bottom" "I")))))
  (:method "toRect" "()~Rect;" () (:public)
    (java-return (java-new "~Rect;" "(IIII)V" (java-field "left") (java-field "top") (java-field "right")
                   (java-field "bottom"))))
  (:method "add" "(~Insets;~Insets;)~Insets;" (a b) (:public :static)
    (java-return (dex-invoke-static :self "of" "(IIII)~Insets;"
                   (dex-add-int (dex-iget a :self "left" "I") (dex-iget b :self "left" "I"))
                   (dex-add-int (dex-iget a :self "top" "I") (dex-iget b :self "top" "I"))
                   (dex-add-int (dex-iget a :self "right" "I") (dex-iget b :self "right" "I"))
                   (dex-add-int (dex-iget a :self "bottom" "I") (dex-iget b :self "bottom" "I")))))
  (:method "subtract" "(~Insets;~Insets;)~Insets;" (a b) (:public :static)
    (java-return (dex-invoke-static :self "of" "(IIII)~Insets;"
                   (dex-sub-int (dex-iget a :self "left" "I") (dex-iget b :self "left" "I"))
                   (dex-sub-int (dex-iget a :self "top" "I") (dex-iget b :self "top" "I"))
                   (dex-sub-int (dex-iget a :self "right" "I") (dex-iget b :self "right" "I"))
                   (dex-sub-int (dex-iget a :self "bottom" "I") (dex-iget b :self "bottom" "I")))))
  (:method "max" "(~Insets;~Insets;)~Insets;" (a b) (:public :static)
    (java-return (dex-invoke-static :self "of" "(IIII)~Insets;"
                   (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget a :self "left" "I")
                     (dex-iget b :self "left" "I"))
                   (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget a :self "top" "I")
                     (dex-iget b :self "top" "I"))
                   (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget a :self "right" "I")
                     (dex-iget b :self "right" "I"))
                   (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget a :self "bottom" "I")
                     (dex-iget b :self "bottom" "I")))))
  (:method "min" "(~Insets;~Insets;)~Insets;" (a b) (:public :static)
    (java-return (dex-invoke-static :self "of" "(IIII)~Insets;"
                   (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget a :self "left" "I")
                     (dex-iget b :self "left" "I"))
                   (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget a :self "top" "I")
                     (dex-iget b :self "top" "I"))
                   (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget a :self "right" "I")
                     (dex-iget b :self "right" "I"))
                   (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget a :self "bottom" "I")
                     (dex-iget b :self "bottom" "I")))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((i 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (java-instance i :self o)
                                  (dex-if-eq (dex-iget i :self "left" "I") (java-field "left")))
                                (dex-if-eq (dex-iget i :self "top" "I") (java-field "top")))
                              (dex-if-eq (dex-iget i :self "right" "I") (java-field "right")))
                            (dex-if-eq (dex-iget i :self "bottom" "I") (java-field "bottom"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int
                     (dex-add-int
                       (dex-mul-int (dex-add-int (dex-mul-int (java-field "left") 31) (java-field "top")) 31)
                       (java-field "right")) 31) (java-field "bottom"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Insets{left=" ("I" (java-field "left")) ", top=" ("I" (java-field "top"))
                   ", right=" ("I" (java-field "right")) ", bottom=" ("I" (java-field "bottom")) "}")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "left"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "top"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "right"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "bottom")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NONE" :self (java-new :self "(IIII)V" 0 0 0 0))))
(java-class "~LinearGradient;"
  (:super "~Shader;" :access (:public) :source t)
  (:method "<init>" "(FFFF[I[F~Shader$TileMode;)V" (x0 y0 x1 y1 colors positions tile) (:public :constructor)
    (dex-invoke-direct this "~Shader;" "<init>" "()V")
    (dex-iput this "~Shader;" "kind" "I" 1)
    (dex-iput-object this "~Shader;" "points" "[F" (java-array "[F" x0 y0 x1 y1))
    (dex-iput-object this "~Shader;" "colors" "[I"
      (dex-check-cast "[I" (dex-invoke-virtual colors "[I" "clone" "()~Object;")))
    (dex-iput-object this "~Shader;" "positions" "[F"
      (if (dex-if-nez positions)
        (dex-check-cast "[F" (dex-invoke-virtual positions "[F" "clone" "()~Object;"))
        0))
    (dex-iput-object this "~Shader;" "tile" "~Shader$TileMode;" tile))
  (:method "<init>" "(FFFF[J[F~Shader$TileMode;)V" (x0 y0 x1 y1 colors positions tile) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFFF[I[F~Shader$TileMode;)V" x0 y0 x1 y1
      (dex-invoke-static "~Shader;" "argb" "([J)[I" colors) positions tile))
  (:method "<init>" "(FFFFII~Shader$TileMode;)V" (x0 y0 x1 y1 color0 color1 tile) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFFF[I[F~Shader$TileMode;)V" x0 y0 x1 y1
      (java-array "[I" color0 color1) 0 tile))
  (:method "<init>" "(FFFFJJ~Shader$TileMode;)V" (x0 y0 x1 y1 color0 color1 tile) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFFF[I[F~Shader$TileMode;)V" x0 y0 x1 y1
      (java-array "[I" (dex-invoke-static "~Color;" "toArgb" "(J)I" color0)
        (dex-invoke-static "~Color;" "toArgb" "(J)I" color1)) 0 tile)))
(java-class "~MaskFilter;" (:super "~Object;" :access (:public) :source t) (:super-init "()V" ()))
(java-class "~Matrix;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("MSCALE_X" 0) ("MSKEW_X" 1) ("MTRANS_X" 2) ("MSKEW_Y" 3) ("MSCALE_Y" 4) ("MTRANS_Y" 5)
    ("MPERSP_0" 6) ("MPERSP_1" 7) ("MPERSP_2" 8))
  (:field "IDENTITY_MATRIX" "~Matrix;" (:public :static :final))
  (:field "m" "[F" (:final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "m" (java-array "[F" (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
                          (dex-int-to-float 0) (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
                          (dex-int-to-float 0) (dex-int-to-float 1))))
  (:method "<init>" "(~Matrix;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "m" (java-array "[F" (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
                          (dex-int-to-float 0) (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
                          (dex-int-to-float 0) (dex-int-to-float 1)))
    (when (dex-if-nez src)
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (dex-iget-object src :self "m" "[F")
        0 (java-field "m") 0 9)))
  (:method "changed" "()V" () ())
  (:method "isIdentity" "()Z" () (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (and
                                  (and
                                    (and
                                      (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 0)
                                                    (dex-int-to-float 1)))
                                      (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 1)
                                                    (dex-int-to-float 0))))
                                    (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 2)
                                                  (dex-int-to-float 0))))
                                  (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 3)
                                                (dex-int-to-float 0))))
                                (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 4) (dex-int-to-float 1))))
                              (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 5) (dex-int-to-float 0))))
                            (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 6) (dex-int-to-float 0))))
                          (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 7) (dex-int-to-float 0))))
                        (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 8) (dex-int-to-float 1)))))))
  (:method "isAffine" "()Z" () (:public)
    (java-return (b2i (and
                        (and
                          (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 6) (dex-int-to-float 0)))
                          (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 7) (dex-int-to-float 0))))
                        (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 8) (dex-int-to-float 1)))))))
  (:method "rectStaysRect" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-self "isAffine" this))
                        (or
                          (and
                            (and
                              (and
                                (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 1) (dex-int-to-float 0)))
                                (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 3) (dex-int-to-float 0))))
                              (dex-if-nez (dex-cmpl-float (dex-aget (java-field "m") 0) (dex-int-to-float 0))))
                            (dex-if-nez (dex-cmpl-float (dex-aget (java-field "m") 4) (dex-int-to-float 0))))
                          (and
                            (and
                              (and
                                (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 0) (dex-int-to-float 0)))
                                (dex-if-eqz (dex-cmpl-float (dex-aget (java-field "m") 4) (dex-int-to-float 0))))
                              (dex-if-nez (dex-cmpl-float (dex-aget (java-field "m") 1) (dex-int-to-float 0))))
                            (dex-if-nez (dex-cmpl-float (dex-aget (java-field "m") 3) (dex-int-to-float 0)))))))))
  (:method "set" "(~Matrix;)V" (src) (:public)
    (java-self "changed" this)
    (if (dex-if-eqz src)
      (java-self "reset" this)
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (dex-iget-object src :self "m" "[F")
        0 (java-field "m") 0 9)))
  (:method "reset" "()V" () (:public)
    (java-self "changed" this)
    (java-self "setValues0" this (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
      (dex-int-to-float 0) (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 0)
      (dex-int-to-float 1)))
  (:method "setValues0" "(FFFFFFFFF)V" (a b c d e f g h i) (:private)
    (let* ((%array-1 (java-field "m")) (%index-2 0)) (dex-aput %array-1 %index-2 a))
    (let* ((%array-3 (java-field "m")) (%index-4 1)) (dex-aput %array-3 %index-4 b))
    (let* ((%array-5 (java-field "m")) (%index-6 2)) (dex-aput %array-5 %index-6 c))
    (let* ((%array-7 (java-field "m")) (%index-8 3)) (dex-aput %array-7 %index-8 d))
    (let* ((%array-9 (java-field "m")) (%index-10 4)) (dex-aput %array-9 %index-10 e))
    (let* ((%array-11 (java-field "m")) (%index-12 5)) (dex-aput %array-11 %index-12 f))
    (let* ((%array-13 (java-field "m")) (%index-14 6)) (dex-aput %array-13 %index-14 g))
    (let* ((%array-15 (java-field "m")) (%index-16 7)) (dex-aput %array-15 %index-16 h))
    (let* ((%array-17 (java-field "m")) (%index-18 8)) (dex-aput %array-17 %index-18 i)))
  (:method "setTranslate" "(FF)V" (dx dy) (:public)
    (java-self "changed" this)
    (java-self "setValues0" this (dex-int-to-float 1) (dex-int-to-float 0) dx (dex-int-to-float 0)
      (dex-int-to-float 1) dy (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 1)))
  (:method "setScale" "(FF)V" (sx sy) (:public)
    (java-self "changed" this)
    (java-self "setValues0" this sx (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 0) sy
      (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 1)))
  (:method "setScale" "(FFFF)V" (sx sy px py) (:public)
    (java-self "changed" this)
    (java-self "setValues0" this sx (dex-int-to-float 0) (dex-sub-float px (dex-mul-float sx px))
      (dex-int-to-float 0) sy (dex-sub-float py (dex-mul-float sy py)) (dex-int-to-float 0)
      (dex-int-to-float 0) (dex-int-to-float 1)))
  (:method "setRotate" "(F)V" (degrees) (:public)
    (dex-invoke-virtual this :self "setRotate" "(FFF)V" degrees (dex-int-to-float 0) (dex-int-to-float 0)))
  (:method "setRotate" "(FFF)V" (degrees px py) (:public)
    (let ((r (dex-invoke-static "~Math;" "toRadians" "(D)D" (dex-float-to-double degrees))))
      (let ((s (dex-double-to-float (dex-invoke-static "~Math;" "sin" "(D)D" r))))
        (let ((c (dex-double-to-float (dex-invoke-static "~Math;" "cos" "(D)D" r))))
          (when (dex-if-ltz (dex-cmpg-float
                              (dex-invoke-static "~Math;" "abs" "(F)F"
                                (dex-rem-float degrees (dex-int-to-float 90))) (dex-const-float #x358637BD)))
            (progn
              (setq s (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I" s)))
              (setq c (dex-int-to-float (dex-invoke-static "~Math;" "round" "(F)I" c)))))
          (dex-invoke-virtual this :self "setSinCos" "(FFFF)V" s c px py)))))
  (:method "setSinCos" "(FFFF)V" (sin cos px py) (:public)
    (java-self "changed" this)
    (java-self "setValues0" this cos (dex-neg-float sin)
      (dex-add-float (dex-mul-float sin py) (dex-mul-float (dex-sub-float (dex-int-to-float 1) cos) px)) sin
      cos
      (dex-add-float (dex-mul-float (dex-neg-float sin) px)
        (dex-mul-float (dex-sub-float (dex-int-to-float 1) cos) py)) (dex-int-to-float 0) (dex-int-to-float 0)
      (dex-int-to-float 1)))
  (:method "setSinCos" "(FF)V" (sin cos) (:public)
    (dex-invoke-virtual this :self "setSinCos" "(FFFF)V" sin cos (dex-int-to-float 0) (dex-int-to-float 0)))
  (:method "setSkew" "(FFFF)V" (kx ky px py) (:public)
    (java-self "changed" this)
    (java-self "setValues0" this (dex-int-to-float 1) kx (dex-mul-float (dex-neg-float kx) py) ky
      (dex-int-to-float 1) (dex-mul-float (dex-neg-float ky) px) (dex-int-to-float 0) (dex-int-to-float 0)
      (dex-int-to-float 1)))
  (:method "setSkew" "(FF)V" (kx ky) (:public)
    (dex-invoke-virtual this :self "setSkew" "(FFFF)V" kx ky (dex-int-to-float 0) (dex-int-to-float 0)))
  (:method "multiply" "([F[F[F)V" (out a b) (:static)
    (let ((r (dex-new-array "[F" 9)))
      (let* ((i 0))
        (java-loop ((dex-if-lt i 3) (setq i (dex-add-int i 1)))
          (let* ((j 0))
            (java-loop ((dex-if-lt j 3) (setq j (dex-add-int j 1)))
              (let* ((%array-5 r) (%index-6 (dex-add-int (dex-mul-int i 3) j)))
                (dex-aput %array-5 %index-6
                  (dex-add-float
                    (dex-add-float (dex-mul-float (dex-aget a (dex-mul-int i 3)) (dex-aget b j))
                      (dex-mul-float (dex-aget a (dex-add-int (dex-mul-int i 3) 1))
                        (dex-aget b (dex-add-int 3 j))))
                    (dex-mul-float (dex-aget a (dex-add-int (dex-mul-int i 3) 2))
                      (dex-aget b (dex-add-int 6 j))))))))))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" r 0 out 0 9)))
  (:method "setConcat" "(~Matrix;~Matrix;)Z" (a b) (:public)
    (java-self "changed" this)
    (java-static "multiply" (java-field "m") (dex-iget-object a :self "m" "[F")
      (dex-iget-object b :self "m" "[F"))
    (java-return 1))
  (:method "pre" "(~Matrix;)Z" (o) (:private)
    (java-self "changed" this)
    (java-static "multiply" (java-field "m") (java-field "m") (dex-iget-object o :self "m" "[F"))
    (java-return 1))
  (:method "post" "(~Matrix;)Z" (o) (:private)
    (java-self "changed" this)
    (java-static "multiply" (java-field "m") (dex-iget-object o :self "m" "[F") (java-field "m"))
    (java-return 1))
  (:method "make" "()~Matrix;" () (:private :static) (java-return (java-new :self "()V")))
  (:method "preTranslate" "(FF)Z" (dx dy) (:public)
    (let ((t% (java-static "make")))
      (java-self "setTranslate" t% dx dy)
      (java-return (java-self "pre" this t%))))
  (:method "preScale" "(FFFF)Z" (sx sy px py) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setScale" "(FFFF)V" sx sy px py)
      (java-return (java-self "pre" this t%))))
  (:method "preScale" "(FF)Z" (sx sy) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setScale" "(FF)V" sx sy)
      (java-return (java-self "pre" this t%))))
  (:method "preRotate" "(FFF)Z" (degrees px py) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setRotate" "(FFF)V" degrees px py)
      (java-return (java-self "pre" this t%))))
  (:method "preRotate" "(F)Z" (degrees) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setRotate" "(F)V" degrees)
      (java-return (java-self "pre" this t%))))
  (:method "preSkew" "(FFFF)Z" (kx ky px py) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setSkew" "(FFFF)V" kx ky px py)
      (java-return (java-self "pre" this t%))))
  (:method "preSkew" "(FF)Z" (kx ky) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setSkew" "(FF)V" kx ky)
      (java-return (java-self "pre" this t%))))
  (:method "preConcat" "(~Matrix;)Z" (other) (:public) (java-return (java-self "pre" this other)))
  (:method "postTranslate" "(FF)Z" (dx dy) (:public)
    (let ((t% (java-static "make")))
      (java-self "setTranslate" t% dx dy)
      (java-return (java-self "post" this t%))))
  (:method "postScale" "(FFFF)Z" (sx sy px py) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setScale" "(FFFF)V" sx sy px py)
      (java-return (java-self "post" this t%))))
  (:method "postScale" "(FF)Z" (sx sy) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setScale" "(FF)V" sx sy)
      (java-return (java-self "post" this t%))))
  (:method "postRotate" "(FFF)Z" (degrees px py) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setRotate" "(FFF)V" degrees px py)
      (java-return (java-self "post" this t%))))
  (:method "postRotate" "(F)Z" (degrees) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setRotate" "(F)V" degrees)
      (java-return (java-self "post" this t%))))
  (:method "postSkew" "(FFFF)Z" (kx ky px py) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setSkew" "(FFFF)V" kx ky px py)
      (java-return (java-self "post" this t%))))
  (:method "postSkew" "(FF)Z" (kx ky) (:public)
    (let ((t% (java-static "make")))
      (dex-invoke-virtual t% :self "setSkew" "(FF)V" kx ky)
      (java-return (java-self "post" this t%))))
  (:method "postConcat" "(~Matrix;)Z" (other) (:public) (java-return (java-self "post" this other)))
  (:method "setRectToRect" "(~RectF;~RectF;~Matrix$ScaleToFit;)Z" (src dst stf) (:public)
    (java-self "changed" this)
    (when (dex-if-nez (dex-invoke-virtual src "~RectF;" "isEmpty" "()Z"))
      (progn (java-self "reset" this) (java-return 0)))
    (let ((sx (dex-div-float (dex-invoke-virtual dst "~RectF;" "width" "()F")
                (dex-invoke-virtual src "~RectF;" "width" "()F"))))
      (let ((sy (dex-div-float (dex-invoke-virtual dst "~RectF;" "height" "()F")
                  (dex-invoke-virtual src "~RectF;" "height" "()F"))))
        (let ((tx 0))
          (let ((ty 0))
            (when (dex-if-ne stf (dex-sget-object "~Matrix$ScaleToFit;" "FILL" "~Matrix$ScaleToFit;"))
              (let ((s (dex-invoke-static "~Math;" "min" "(FF)F" sx sy))) (setq sx (setq sy s))))
            (setq tx (dex-sub-float (dex-iget dst "~RectF;" "left" "F")
                       (dex-mul-float (dex-iget src "~RectF;" "left" "F") sx)))
            (setq ty (dex-sub-float (dex-iget dst "~RectF;" "top" "F")
                       (dex-mul-float (dex-iget src "~RectF;" "top" "F") sy)))
            (when (or
                    (dex-if-eq stf (dex-sget-object "~Matrix$ScaleToFit;" "CENTER" "~Matrix$ScaleToFit;"))
                    (dex-if-eq stf (dex-sget-object "~Matrix$ScaleToFit;" "END" "~Matrix$ScaleToFit;")))
              (let ((dx (dex-sub-float (dex-invoke-virtual dst "~RectF;" "width" "()F")
                          (dex-mul-float (dex-invoke-virtual src "~RectF;" "width" "()F") sx))))
                (let ((dy (dex-sub-float (dex-invoke-virtual dst "~RectF;" "height" "()F")
                            (dex-mul-float (dex-invoke-virtual src "~RectF;" "height" "()F") sy))))
                  (when (dex-if-eq stf (dex-sget-object "~Matrix$ScaleToFit;" "CENTER" "~Matrix$ScaleToFit;"))
                    (progn
                      (setq dx (dex-div-float dx (dex-int-to-float 2)))
                      (setq dy (dex-div-float dy (dex-int-to-float 2)))))
                  (setq tx (dex-add-float tx dx))
                  (setq ty (dex-add-float ty dy)))))
            (java-self "setValues0" this sx (dex-int-to-float 0) tx (dex-int-to-float 0) sy ty
              (dex-int-to-float 0) (dex-int-to-float 0) (dex-int-to-float 1))
            (java-return 1))))))
  (:method "setPolyToPoly" "([FI[FII)Z" (src src-index dst dst-index point-count) (:public)
    (when (dex-if-eqz point-count) (progn (java-self "reset" this) (java-return 1)))
    (when (dex-if-eq point-count 1)
      (progn
        (java-self "setTranslate" this (dex-sub-float (dex-aget dst dst-index) (dex-aget src src-index))
          (dex-sub-float (dex-aget dst (dex-add-int dst-index 1)) (dex-aget src (dex-add-int src-index 1))))
        (java-return 1)))
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (java-string "snx: Matrix.setPolyToPoly with " ("I" point-count) " points"))))
  (:method "invert" "(~Matrix;)Z" (inverse) (:public)
    (let ((a (java-field "m")))
      (let ((det (dex-add-double
                   (dex-sub-double
                     (dex-mul-double (dex-float-to-double (dex-aget a 0))
                       (dex-sub-double
                         (dex-mul-double (dex-float-to-double (dex-aget a 4))
                           (dex-float-to-double (dex-aget a 8)))
                         (dex-mul-double (dex-float-to-double (dex-aget a 5))
                           (dex-float-to-double (dex-aget a 7)))))
                     (dex-mul-double (dex-float-to-double (dex-aget a 1))
                       (dex-sub-double
                         (dex-mul-double (dex-float-to-double (dex-aget a 3))
                           (dex-float-to-double (dex-aget a 8)))
                         (dex-mul-double (dex-float-to-double (dex-aget a 5))
                           (dex-float-to-double (dex-aget a 6))))))
                   (dex-mul-double (dex-float-to-double (dex-aget a 2))
                     (dex-sub-double
                       (dex-mul-double (dex-float-to-double (dex-aget a 3))
                         (dex-float-to-double (dex-aget a 7)))
                       (dex-mul-double (dex-float-to-double (dex-aget a 4))
                         (dex-float-to-double (dex-aget a 6))))))))
        (when (or
                (dex-if-eqz (dex-cmpl-double det (dex-int-to-double 0)))
                (dex-if-nez (dex-invoke-static "~Double;" "isNaN" "(D)Z" det)))
          (java-return 0))
        (let ((d (dex-div-double (dex-int-to-double 1) det)))
          (let ((r (java-array "[F"
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 4)
                                                                     (dex-aget a 8)) (dex-mul-float
                                                                                       (dex-aget a 5) (dex-aget
                                                                                                        a 7))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 2)
                                                                     (dex-aget a 7)) (dex-mul-float
                                                                                       (dex-aget a 1) (dex-aget
                                                                                                        a 8))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 1)
                                                                     (dex-aget a 5)) (dex-mul-float
                                                                                       (dex-aget a 2) (dex-aget
                                                                                                        a 4))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 5)
                                                                     (dex-aget a 6)) (dex-mul-float
                                                                                       (dex-aget a 3) (dex-aget
                                                                                                        a 8))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 0)
                                                                     (dex-aget a 8)) (dex-mul-float
                                                                                       (dex-aget a 2) (dex-aget
                                                                                                        a 6))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 2)
                                                                     (dex-aget a 3)) (dex-mul-float
                                                                                       (dex-aget a 0) (dex-aget
                                                                                                        a 5))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 3)
                                                                     (dex-aget a 7)) (dex-mul-float
                                                                                       (dex-aget a 4) (dex-aget
                                                                                                        a 6))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 1)
                                                                     (dex-aget a 6)) (dex-mul-float
                                                                                       (dex-aget a 0) (dex-aget
                                                                                                        a 7))))
                                            d))
                     (dex-double-to-float (dex-mul-double
                                            (dex-float-to-double (dex-sub-float
                                                                   (dex-mul-float (dex-aget a 0)
                                                                     (dex-aget a 4)) (dex-mul-float
                                                                                       (dex-aget a 1) (dex-aget
                                                                                                        a 3))))
                                            d)))))
            (when (dex-if-nez inverse)
              (progn
                (java-self "changed" inverse)
                (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" r 0
                  (dex-iget-object inverse :self "m" "[F") 0 9)))
            (java-return 1))))))
  (:method "mapPoints" "([FI[FII)V" (dst dst-index src src-index point-count) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i point-count) (setq i (dex-add-int i 1)))
        (let ((x (dex-aget src (dex-add-int src-index (dex-mul-int 2 i)))))
          (let ((y (dex-aget src (dex-add-int (dex-add-int src-index (dex-mul-int 2 i)) 1))))
            (let ((w (dex-add-float
                       (dex-add-float (dex-mul-float (dex-aget (java-field "m") 6) x)
                         (dex-mul-float (dex-aget (java-field "m") 7) y)) (dex-aget (java-field "m") 8))))
              (let ((nx (dex-add-float
                          (dex-add-float (dex-mul-float (dex-aget (java-field "m") 0) x)
                            (dex-mul-float (dex-aget (java-field "m") 1) y)) (dex-aget (java-field "m") 2))))
                (let ((ny (dex-add-float
                            (dex-add-float (dex-mul-float (dex-aget (java-field "m") 3) x)
                              (dex-mul-float (dex-aget (java-field "m") 4) y)) (dex-aget (java-field "m") 5))))
                  (when (and
                          (dex-if-nez (dex-cmpl-float w (dex-int-to-float 1)))
                          (dex-if-nez (dex-cmpl-float w (dex-int-to-float 0))))
                    (progn (setq nx (dex-div-float nx w)) (setq ny (dex-div-float ny w))))
                  (let* ((%array-3 dst) (%index-4 (dex-add-int dst-index (dex-mul-int 2 i))))
                    (dex-aput %array-3 %index-4 nx))
                  (let* ((%array-5 dst) (%index-6 (dex-add-int (dex-add-int dst-index (dex-mul-int 2 i)) 1)))
                    (dex-aput %array-5 %index-6 ny))))))))))
  (:method "mapPoints" "([F[F)V" (dst src) (:public)
    (dex-invoke-virtual this :self "mapPoints" "([FI[FII)V" dst 0 src 0 (dex-shr-int (dex-array-length src) 1)))
  (:method "mapPoints" "([F)V" (pts) (:public)
    (dex-invoke-virtual this :self "mapPoints" "([FI[FII)V" pts 0 pts 0 (dex-shr-int (dex-array-length pts) 1)))
  (:method "mapVectors" "([FI[FII)V" (dst dst-index src src-index vector-count) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i vector-count) (setq i (dex-add-int i 1)))
        (let ((x (dex-aget src (dex-add-int src-index (dex-mul-int 2 i)))))
          (let ((y (dex-aget src (dex-add-int (dex-add-int src-index (dex-mul-int 2 i)) 1))))
            (let* ((%array-3 dst) (%index-4 (dex-add-int dst-index (dex-mul-int 2 i))))
              (dex-aput %array-3 %index-4
                (dex-add-float (dex-mul-float (dex-aget (java-field "m") 0) x)
                  (dex-mul-float (dex-aget (java-field "m") 1) y))))
            (let* ((%array-5 dst) (%index-6 (dex-add-int (dex-add-int dst-index (dex-mul-int 2 i)) 1)))
              (dex-aput %array-5 %index-6
                (dex-add-float (dex-mul-float (dex-aget (java-field "m") 3) x)
                  (dex-mul-float (dex-aget (java-field "m") 4) y)))))))))
  (:method "mapVectors" "([F)V" (vecs) (:public)
    (dex-invoke-virtual this :self "mapVectors" "([FI[FII)V" vecs 0 vecs 0
      (dex-shr-int (dex-array-length vecs) 1)))
  (:method "mapVectors" "([F[F)V" (dst src) (:public)
    (dex-invoke-virtual this :self "mapVectors" "([FI[FII)V" dst 0 src 0
      (dex-shr-int (dex-array-length src) 1)))
  (:method "mapRect" "(~RectF;~RectF;)Z" (dst src) (:public)
    (let ((p (java-array "[F" (dex-iget src "~RectF;" "left" "F") (dex-iget src "~RectF;" "top" "F")
               (dex-iget src "~RectF;" "right" "F") (dex-iget src "~RectF;" "top" "F")
               (dex-iget src "~RectF;" "right" "F") (dex-iget src "~RectF;" "bottom" "F")
               (dex-iget src "~RectF;" "left" "F") (dex-iget src "~RectF;" "bottom" "F"))))
      (dex-invoke-virtual this :self "mapPoints" "([F)V" p)
      (dex-invoke-virtual dst "~RectF;" "set" "(FFFF)V"
        (dex-invoke-static "~Math;" "min" "(FF)F"
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-aget p 0) (dex-aget p 2))
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-aget p 4) (dex-aget p 6)))
        (dex-invoke-static "~Math;" "min" "(FF)F"
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-aget p 1) (dex-aget p 3))
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-aget p 5) (dex-aget p 7)))
        (dex-invoke-static "~Math;" "max" "(FF)F"
          (dex-invoke-static "~Math;" "max" "(FF)F" (dex-aget p 0) (dex-aget p 2))
          (dex-invoke-static "~Math;" "max" "(FF)F" (dex-aget p 4) (dex-aget p 6)))
        (dex-invoke-static "~Math;" "max" "(FF)F"
          (dex-invoke-static "~Math;" "max" "(FF)F" (dex-aget p 1) (dex-aget p 3))
          (dex-invoke-static "~Math;" "max" "(FF)F" (dex-aget p 5) (dex-aget p 7))))
      (java-return (java-self "rectStaysRect" this))))
  (:method "mapRect" "(~RectF;)Z" (rect) (:public)
    (java-return (dex-invoke-virtual this :self "mapRect" "(~RectF;~RectF;)Z" rect rect)))
  (:method "mapRadius" "(F)F" (radius) (:public)
    (let ((v (java-array "[F" radius (dex-int-to-float 0) (dex-int-to-float 0) radius)))
      (dex-invoke-virtual this :self "mapVectors" "([F)V" v)
      (java-return (dex-double-to-float (dex-invoke-static "~Math;" "sqrt" "(D)D"
                                          (dex-mul-double
                                            (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                              (dex-float-to-double (dex-aget v 0))
                                              (dex-float-to-double (dex-aget v 1)))
                                            (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                              (dex-float-to-double (dex-aget v 2))
                                              (dex-float-to-double (dex-aget v 3)))))))))
  (:method "getValues" "([F)V" (values) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "m") 0 values 0 9))
  (:method "setValues" "([F)V" (values) (:public)
    (java-self "changed" this)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" values 0 (java-field "m") 0 9))
  (:get "values" "m")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((x 0))
      (block method
        (java-return (b2i (and
                            (java-instance x :self o)
                            (dex-if-nez (dex-invoke-static "~Arrays;" "equals" "([F[F)Z" (java-field "m")
                                          (dex-iget-object x :self "m" "[F")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Arrays;" "hashCode" "([F)I" (java-field "m"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Matrix" ("~String;" (dex-invoke-static "~Arrays;" "toString" "([F)~String;"
                                                     (java-field "m"))))))
  (:method "toShortString" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Arrays;" "toString" "([F)~String;" (java-field "m"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "IDENTITY_MATRIX" :self (java-new "~Matrix$1;" "()V"))))
(java-class "~Matrix$1;"
  (:super "~Matrix;" :source t)
  (:super-init "()V" () (:constructor))
  (:method "changed" "()V" () ()
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (dex-const-string "Matrix can not be modified")))))
(java-class "~Matrix$ScaleToFit;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Matrix;")
  (:enums "FILL" "START" "CENTER" "END")
  (:field "$VALUES" "[~Matrix$ScaleToFit;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "FILL" :self (java-new :self "(~String;I)V" (dex-const-string "FILL") 0))
    (dex-sput-object :self "START" :self (java-new :self "(~String;I)V" (dex-const-string "START") 1))
    (dex-sput-object :self "CENTER" :self (java-new :self "(~String;I)V" (dex-const-string "CENTER") 2))
    (dex-sput-object :self "END" :self (java-new :self "(~String;I)V" (dex-const-string "END") 3))
    (let ((%values (dex-new-array "[~Matrix$ScaleToFit;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "FILL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "START" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "CENTER" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "END" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Movie;"
  (:super "~Object;" :access (:public) :source t)
  (:field "frame" "~Bitmap;" (:private :final))
  (:method "<init>" "(~Bitmap;)V" (frame) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "frame" frame))
  (:method "decodeStream" "(~InputStream;)~Movie;" (is) (:public :static)
    (let ((b (dex-invoke-static "~BitmapFactory;" "decodeStream" "(~InputStream;)~Bitmap;" is)))
      (java-return (if (dex-if-nez b) (java-new :self "(~Bitmap;)V" b) 0))))
  (:method "decodeByteArray" "([BII)~Movie;" (data offset length) (:public :static)
    (let ((b (dex-invoke-static "~BitmapFactory;" "decodeByteArray" "([BII)~Bitmap;" data offset length)))
      (java-return (if (dex-if-nez b) (java-new :self "(~Bitmap;)V" b) 0))))
  (:method "decodeFile" "(~String;)~Movie;" (path-name) (:public :static)
    (let ((b (dex-invoke-static "~BitmapFactory;" "decodeFile" "(~String;)~Bitmap;" path-name)))
      (java-return (if (dex-if-nez b) (java-new :self "(~Bitmap;)V" b) 0))))
  (:method "width" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "frame") "~Bitmap;" "getWidth" "()I")))
  (:method "height" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "frame") "~Bitmap;" "getHeight" "()I")))
  (:method "isOpaque" "()Z" () (:public)
    (java-return (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "frame") "~Bitmap;" "hasAlpha" "()Z"))))))
  (:method "duration" "()I" () (:public) (java-return 0))
  (:method "setTime" "(I)Z" (relative-milliseconds) (:public) (java-return 1))
  (:method "draw" "(~Canvas;FF~Paint;)V" (canvas x y paint) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawBitmap" "(~Bitmap;FF~Paint;)V" (java-field "frame") x y paint))
  (:method "draw" "(~Canvas;FF)V" (canvas x y) (:public)
    (dex-invoke-virtual this :self "draw" "(~Canvas;FF~Paint;)V" canvas x y 0)))
(java-class "~NinePatch;"
  (:super "~Object;" :access (:public) :source t)
  (:field "bitmap" "~Bitmap;" (:private :final))
  (:fields "[I" (:private :final) "xDivs" "yDivs")
  (:method "<init>" "(~Bitmap;[B)V" (bitmap chunk) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Bitmap;[B~String;)V" bitmap chunk 0))
  (:method "<init>" "(~Bitmap;[B~String;)V" (bitmap chunk src-name) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bitmap" bitmap)
    (let ((valid (java-static "isNinePatchChunk" chunk)))
      (let ((nx (if (dex-if-nez valid) (dex-and-int (dex-aget-byte chunk 1) 255) 0)))
        (let ((ny (if (dex-if-nez valid) (dex-and-int (dex-aget-byte chunk 2) 255) 0)))
          (when (and
                  (dex-if-nez valid)
                  (dex-if-lt (dex-array-length chunk) (dex-add-int 32 (dex-mul-int 4 (dex-add-int nx ny)))))
            (setq nx (setq ny 0)))
          (java-set-field "xDivs" (java-static "divs" chunk 32 nx))
          (java-set-field "yDivs" (java-static "divs" chunk (dex-add-int 32 (dex-mul-int 4 nx)) ny))))))
  (:method "divs" "([BII)[I" (chunk at count) (:private :static)
    (let ((d (dex-new-array "[I" (dex-and-int count (dex-not-int 1)))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length d)) (setq i (dex-add-int i 1)))
          (let* ((%array-3 d) (%index-4 i))
            (dex-aput %array-3 %index-4
              (dex-invoke-static "~BitmapFactory;" "chunk32" "([BI)I" chunk (dex-add-int at (dex-mul-int 4 i)))))))
      (java-return d)))
  (:get "getBitmap" "bitmap")
  (:delegate "getWidth" "()I" () "bitmap")
  (:delegate "getHeight" "()I" () "bitmap")
  (:method "draw" "(~Canvas;~RectF;)V" (canvas location) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawPatch" "(~NinePatch;~RectF;~Paint;)V" this location 0))
  (:method "draw" "(~Canvas;~Rect;)V" (canvas location) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawPatch" "(~NinePatch;~Rect;~Paint;)V" this location 0))
  (:method "draw" "(~Canvas;~Rect;~Paint;)V" (canvas location paint) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawPatch" "(~NinePatch;~Rect;~Paint;)V" this location paint))
  (:method "isNinePatchChunk" "([B)Z" (chunk) (:public :static)
    (java-return (b2i (and
                        (and (dex-if-nez chunk) (dex-if-ge (dex-array-length chunk) 32))
                        (dex-if-ne (dex-aget-byte chunk 0) -1)))))
  (:method "edges" "([IIFF[F[F)I" (divs size left right src dst) (:private :static)
    (let ((n 0))
      (let* ((%array-1 src)
             (%index-2 (let* ((%old-3 n) (%new-4 (dex-add-int %old-3 1))) (setq n %new-4) %old-3)))
        (dex-aput %array-1 %index-2 (dex-int-to-float 0)))
      (java-for-each (d "[I" divs)
        (let ((e (dex-invoke-static "~Math;" "max" "(FF)F" (dex-aget src (dex-sub-int n 1))
                   (dex-int-to-float (dex-invoke-static "~Math;" "min" "(II)I" size d)))))
          (let* ((%array-7 src)
                 (%index-8 (let* ((%old-9 n) (%new-10 (dex-add-int %old-9 1))) (setq n %new-10) %old-9)))
            (dex-aput %array-7 %index-8 e))))
      (let* ((%array-11 src)
             (%index-12 (let* ((%old-13 n) (%new-14 (dex-add-int %old-13 1))) (setq n %new-14) %old-13)))
        (dex-aput %array-11 %index-12 (dex-int-to-float size)))
      (let ((stretch (dex-int-to-float 0)))
        (let* ((i 1))
          (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
            (when (dex-if-eqz (dex-and-int i 1))
              (setq stretch (dex-add-float stretch (dex-sub-float (dex-aget src i)
                                                     (dex-aget src (dex-sub-int i 1))))))))
        (let ((fixed (dex-sub-float (dex-int-to-float size) stretch)))
          (let ((room (dex-sub-float right left)))
            (let ((fixed-scale (if (and
                                     (dex-if-gtz (dex-cmpl-float fixed room))
                                     (dex-if-gtz (dex-cmpl-float fixed (dex-int-to-float 0))))
                                 (dex-div-float room fixed)
                                 (dex-int-to-float 1))))
              (let ((extra (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                             (dex-sub-float room fixed))))
                (let* ((%array-18 dst) (%index-19 0)) (dex-aput %array-18 %index-19 left))
                (let* ((i-2 1))
                  (java-loop ((dex-if-lt i-2 n) (setq i-2 (dex-add-int i-2 1)))
                    (let ((part (dex-sub-float (dex-aget src i-2) (dex-aget src (dex-sub-int i-2 1)))))
                      (let ((stretchable (b2i (dex-if-eqz (dex-and-int i-2 1)))))
                        (let ((out (if (dex-if-nez stretchable)
                                     (if (dex-if-gtz (dex-cmpl-float stretch (dex-int-to-float 0)))
                                       (dex-div-float (dex-mul-float extra part) stretch)
                                       (dex-int-to-float 0))
                                     (dex-mul-float part fixed-scale))))
                          (let* ((%array-22 dst) (%index-23 i-2))
                            (dex-aput %array-22 %index-23
                              (dex-add-float (dex-aget dst (dex-sub-int i-2 1)) out))))))))
                (let* ((%array-25 dst) (%index-26 (dex-sub-int n 1))) (dex-aput %array-25 %index-26 right))
                (java-return n))))))))
  (:method "drawStretched" "(~Canvas;~RectF;~Paint;)V" (canvas location paint) ()
    (when (and
            (dex-if-eqz (dex-array-length (java-field "xDivs")))
            (dex-if-eqz (dex-array-length (java-field "yDivs"))))
      (progn
        (dex-invoke-virtual canvas "~Canvas;" "drawBitmap" "(~Bitmap;~Rect;~RectF;~Paint;)V"
          (java-field "bitmap") 0 location paint)
        (java-return)))
    (let ((sx (dex-new-array "[F" (dex-add-int (dex-array-length (java-field "xDivs")) 2))))
      (let ((dx (dex-new-array "[F" (dex-add-int (dex-array-length (java-field "xDivs")) 2))))
        (let ((sy (dex-new-array "[F" (dex-add-int (dex-array-length (java-field "yDivs")) 2))))
          (let ((dy (dex-new-array "[F" (dex-add-int (dex-array-length (java-field "yDivs")) 2))))
            (let ((nx (java-static "edges" (java-field "xDivs")
                        (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "getWidth" "()I")
                        (dex-iget location "~RectF;" "left" "F") (dex-iget location "~RectF;" "right" "F") sx
                        dx)))
              (let ((ny (java-static "edges" (java-field "yDivs")
                          (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "getHeight" "()I")
                          (dex-iget location "~RectF;" "top" "F") (dex-iget location "~RectF;" "bottom" "F")
                          sy dy)))
                (let ((src (java-new "~Rect;" "()V")))
                  (let ((dst (java-new "~RectF;" "()V")))
                    (let* ((j 1))
                      (java-loop ((dex-if-lt j ny) (setq j (dex-add-int j 1)))
                        (when (or
                                (dex-if-lez (dex-cmpg-float (dex-aget sy j) (dex-aget sy (dex-sub-int j 1))))
                                (dex-if-lez (dex-cmpg-float (dex-aget dy j) (dex-aget dy (dex-sub-int j 1)))))
                          (return-from continue))
                        (let* ((i 1))
                          (java-loop ((dex-if-lt i nx) (setq i (dex-add-int i 1)))
                            (when (or
                                    (dex-if-lez (dex-cmpg-float (dex-aget sx i)
                                                  (dex-aget sx (dex-sub-int i 1))))
                                    (dex-if-lez (dex-cmpg-float (dex-aget dx i)
                                                  (dex-aget dx (dex-sub-int i 1)))))
                              (return-from continue))
                            (dex-invoke-virtual src "~Rect;" "set" "(IIII)V"
                              (dex-float-to-int (dex-aget sx (dex-sub-int i 1)))
                              (dex-float-to-int (dex-aget sy (dex-sub-int j 1)))
                              (dex-float-to-int (dex-aget sx i)) (dex-float-to-int (dex-aget sy j)))
                            (dex-invoke-virtual dst "~RectF;" "set" "(FFFF)V" (dex-aget dx (dex-sub-int i 1))
                              (dex-aget dy (dex-sub-int j 1)) (dex-aget dx i) (dex-aget dy j))
                            (dex-invoke-virtual canvas "~Canvas;" "drawBitmap"
                              "(~Bitmap;~Rect;~RectF;~Paint;)V" (java-field "bitmap") src dst paint)))))))))))))))
(java-class "~Outline;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("MODE_EMPTY" 0) ("MODE_ROUND_RECT" 1) ("MODE_PATH" 2))
  (:field "mMode" "I" (:public))
  (:field "mRect" "~Rect;" (:public :final))
  (:field "mRadius" "F" (:public))
  (:field "mPath" "~Path;" (:public))
  (:field "mAlpha" "F" (:public))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mMode" (java-sget "MODE_EMPTY"))
    (java-set-field "mRect" (java-new "~Rect;" "()V"))
    (java-set-field "mRadius" (dex-sget "~Float;" "NEGATIVE_INFINITY" "F")))
  (:method "<init>" "(~Outline;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mMode" (java-sget "MODE_EMPTY"))
    (java-set-field "mRect" (java-new "~Rect;" "()V"))
    (java-set-field "mRadius" (dex-sget "~Float;" "NEGATIVE_INFINITY" "F"))
    (java-self "set" this src))
  (:method "setEmpty" "()V" () (:public)
    (java-set-field "mMode" (java-sget "MODE_EMPTY"))
    (dex-invoke-virtual (java-field "mRect") "~Rect;" "setEmpty" "()V")
    (java-set-field "mRadius" (dex-sget "~Float;" "NEGATIVE_INFINITY" "F"))
    (java-set-field "mPath" 0))
  (:method "isEmpty" "()Z" () (:public)
    (java-return (b2i (dex-if-eq (java-field "mMode") (java-sget "MODE_EMPTY")))))
  (:method "canClip" "()Z" () (:public) (java-return 1))
  (:set "setAlpha" "mAlpha" alpha)
  (:get "getAlpha" "mAlpha")
  (:method "set" "(~Outline;)V" (src) (:public)
    (java-set-field "mMode" (dex-iget src :self "mMode" "I"))
    (dex-invoke-virtual (java-field "mRect") "~Rect;" "set" "(~Rect;)V"
      (dex-iget-object src :self "mRect" "~Rect;"))
    (java-set-field "mRadius" (dex-iget src :self "mRadius" "F"))
    (java-set-field "mPath" (if (dex-if-nez (dex-iget-object src :self "mPath" "~Path;"))
                              (java-new "~Path;" "(~Path;)V" (dex-iget-object src :self "mPath" "~Path;"))
                              0))
    (java-set-field "mAlpha" (dex-iget src :self "mAlpha" "F")))
  (:method "setRect" "(IIII)V" (left top right bottom) (:public)
    (dex-invoke-virtual this :self "setRoundRect" "(IIIIF)V" left top right bottom (dex-int-to-float 0)))
  (:method "setRect" "(~Rect;)V" (r) (:public)
    (dex-invoke-virtual this :self "setRect" "(IIII)V" (dex-iget r "~Rect;" "left" "I")
      (dex-iget r "~Rect;" "top" "I") (dex-iget r "~Rect;" "right" "I") (dex-iget r "~Rect;" "bottom" "I")))
  (:method "setRoundRect" "(IIIIF)V" (left top right bottom radius) (:public)
    (when (or (dex-if-ge left right) (dex-if-ge top bottom))
      (progn (java-self "setEmpty" this) (java-return)))
    (java-set-field "mMode" (java-sget "MODE_ROUND_RECT"))
    (dex-invoke-virtual (java-field "mRect") "~Rect;" "set" "(IIII)V" left top right bottom)
    (java-set-field "mRadius" radius)
    (java-set-field "mPath" 0))
  (:method "setRoundRect" "(~Rect;F)V" (r radius) (:public)
    (dex-invoke-virtual this :self "setRoundRect" "(IIIIF)V" (dex-iget r "~Rect;" "left" "I")
      (dex-iget r "~Rect;" "top" "I") (dex-iget r "~Rect;" "right" "I") (dex-iget r "~Rect;" "bottom" "I")
      radius))
  (:method "getRect" "(~Rect;)Z" (out-rect) (:public)
    (when (dex-if-ne (java-field "mMode") (java-sget "MODE_ROUND_RECT")) (java-return 0))
    (dex-invoke-virtual out-rect "~Rect;" "set" "(~Rect;)V" (java-field "mRect"))
    (java-return 1))
  (:get "getRadius" "mRadius")
  (:method "setOval" "(IIII)V" (left top right bottom) (:public)
    (when (or (dex-if-ge left right) (dex-if-ge top bottom))
      (progn (java-self "setEmpty" this) (java-return)))
    (when (dex-if-eq (dex-sub-int bottom top) (dex-sub-int right left))
      (progn
        (dex-invoke-virtual this :self "setRoundRect" "(IIIIF)V" left top right bottom
          (dex-div-float (dex-int-to-float (dex-sub-int bottom top)) (dex-const-float #x40000000)))
        (java-return)))
    (let ((p (java-new "~Path;" "()V")))
      (dex-invoke-virtual p "~Path;" "addOval" "(FFFF~Path$Direction;)V" (dex-int-to-float left)
        (dex-int-to-float top) (dex-int-to-float right) (dex-int-to-float bottom)
        (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
      (java-self "setPath" this p)))
  (:method "setOval" "(~Rect;)V" (r) (:public)
    (dex-invoke-virtual this :self "setOval" "(IIII)V" (dex-iget r "~Rect;" "left" "I")
      (dex-iget r "~Rect;" "top" "I") (dex-iget r "~Rect;" "right" "I") (dex-iget r "~Rect;" "bottom" "I")))
  (:method "setPath" "(~Path;)V" (path) (:public)
    (when (dex-if-nez (dex-invoke-virtual path "~Path;" "isEmpty" "()Z"))
      (progn (java-self "setEmpty" this) (java-return)))
    (java-set-field "mMode" (java-sget "MODE_PATH"))
    (java-set-field "mPath" (java-new "~Path;" "(~Path;)V" path))
    (dex-invoke-virtual (java-field "mRect") "~Rect;" "setEmpty" "()V")
    (java-set-field "mRadius" (dex-sget "~Float;" "NEGATIVE_INFINITY" "F")))
  (:method "setConvexPath" "(~Path;)V" (convex-path) (:public) (java-self "setPath" this convex-path))
  (:method "offset" "(II)V" (dx dy) (:public)
    (if (dex-if-eq (java-field "mMode") (java-sget "MODE_ROUND_RECT"))
      (dex-invoke-virtual (java-field "mRect") "~Rect;" "offset" "(II)V" dx dy)
      (when (dex-if-eq (java-field "mMode") (java-sget "MODE_PATH"))
        (dex-invoke-virtual (java-field "mPath") "~Path;" "offset" "(FF)V" (dex-int-to-float dx)
          (dex-int-to-float dy))))))
(java-class "~Paint;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("ANTI_ALIAS_FLAG" 1) ("FILTER_BITMAP_FLAG" 2) ("DITHER_FLAG" 4) ("UNDERLINE_TEXT_FLAG" 8)
    ("STRIKE_THRU_TEXT_FLAG" 16) ("FAKE_BOLD_TEXT_FLAG" 32) ("LINEAR_TEXT_FLAG" 64) ("SUBPIXEL_TEXT_FLAG" 128)
    ("EMBEDDED_BITMAP_TEXT_FLAG" 1024) ("HINTING_OFF" 0) ("HINTING_ON" 1) ("BIDI_LTR" 0) ("BIDI_RTL" 1)
    ("BIDI_DEFAULT_LTR" 2) ("BIDI_DEFAULT_RTL" 3) ("BIDI_FORCE_LTR" 4) ("BIDI_FORCE_RTL" 5) ("CURSOR_AFTER" 0)
    ("CURSOR_AT_OR_AFTER" 1) ("CURSOR_BEFORE" 2) ("CURSOR_AT_OR_BEFORE" 3) ("CURSOR_AT" 4)
    ("START_HYPHEN_EDIT_NO_EDIT" 0) ("END_HYPHEN_EDIT_NO_EDIT" 0) ("TEXT_RUN_FLAG_LEFT_EDGE" 1)
    ("TEXT_RUN_FLAG_RIGHT_EDGE" 2))
  (:fields "I" (:private) "flags" "color")
  (:field "style" "~Paint$Style;" (:private))
  (:field "cap" "~Paint$Cap;" (:private))
  (:field "join" "~Paint$Join;" (:private))
  (:fields "F" (:private) "strokeWidth" "miter" "textSize" "textScaleX" "textSkewX" "letterSpacing"
    "wordSpacing")
  (:field "typeface" "~Typeface;" (:private))
  (:field "align" "~Paint$Align;" (:private))
  (:field "shader" "~Shader;" (:private))
  (:field "colorFilter" "~ColorFilter;" (:private))
  (:field "blend" "~BlendMode;" (:private))
  (:field "xfermode" "~Xfermode;" (:private))
  (:field "pathEffect" "~PathEffect;" (:private))
  (:field "maskFilter" "~MaskFilter;" (:private))
  (:fields "F" (:private) "shadowRadius" "shadowDx" "shadowDy")
  (:field "shadowColor" "I" (:private))
  (:field "locale" "~Locale;" (:private))
  (:fields "~String;" (:private) "fontFeatures" "fontVariations")
  (:fields "I" (:private) "hinting" "startHyphen" "endHyphen")
  (:field "elegantTextHeight" "Z" (:private))
  (:fields "F" (:private) "underlinePosition" "underlineThickness")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(I)V" (java-sget "ANTI_ALIAS_FLAG")))
  (:method "<init>" "(I)V" (flags) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "color" -16777216)
    (java-set-field "style" (dex-sget-object "~Paint$Style;" "FILL" "~Paint$Style;"))
    (java-set-field "cap" (dex-sget-object "~Paint$Cap;" "BUTT" "~Paint$Cap;"))
    (java-set-field "join" (dex-sget-object "~Paint$Join;" "MITER" "~Paint$Join;"))
    (java-set-field "miter" (dex-int-to-float 4))
    (java-set-field "textSize" (dex-int-to-float 12))
    (java-set-field "textScaleX" (dex-int-to-float 1))
    (java-set-field "align" (dex-sget-object "~Paint$Align;" "LEFT" "~Paint$Align;"))
    (java-set-field "locale" (dex-invoke-static "~Locale;" "getDefault" "()~Locale;"))
    (java-set-field "hinting" (java-sget "HINTING_ON"))
    (java-set-field "flags" (dex-or-int flags (java-sget "DITHER_FLAG"))))
  (:method "<init>" "(~Paint;)V" (paint) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "color" -16777216)
    (java-set-field "style" (dex-sget-object "~Paint$Style;" "FILL" "~Paint$Style;"))
    (java-set-field "cap" (dex-sget-object "~Paint$Cap;" "BUTT" "~Paint$Cap;"))
    (java-set-field "join" (dex-sget-object "~Paint$Join;" "MITER" "~Paint$Join;"))
    (java-set-field "miter" (dex-int-to-float 4))
    (java-set-field "textSize" (dex-int-to-float 12))
    (java-set-field "textScaleX" (dex-int-to-float 1))
    (java-set-field "align" (dex-sget-object "~Paint$Align;" "LEFT" "~Paint$Align;"))
    (java-set-field "locale" (dex-invoke-static "~Locale;" "getDefault" "()~Locale;"))
    (java-set-field "hinting" (java-sget "HINTING_ON"))
    (java-self "set" this paint))
  (:method "reset" "()V" () (:public) (java-self "set" this (java-new :self "()V")))
  (:method "set" "(~Paint;)V" (src) (:public)
    (when (dex-if-eq src this) (java-return))
    (java-set-field "flags" (dex-iget src :self "flags" "I"))
    (java-set-field "color" (dex-iget src :self "color" "I"))
    (java-set-field "style" (dex-iget-object src :self "style" "~Paint$Style;"))
    (java-set-field "cap" (dex-iget-object src :self "cap" "~Paint$Cap;"))
    (java-set-field "join" (dex-iget-object src :self "join" "~Paint$Join;"))
    (java-set-field "strokeWidth" (dex-iget src :self "strokeWidth" "F"))
    (java-set-field "miter" (dex-iget src :self "miter" "F"))
    (java-set-field "textSize" (dex-iget src :self "textSize" "F"))
    (java-set-field "textScaleX" (dex-iget src :self "textScaleX" "F"))
    (java-set-field "textSkewX" (dex-iget src :self "textSkewX" "F"))
    (java-set-field "letterSpacing" (dex-iget src :self "letterSpacing" "F"))
    (java-set-field "wordSpacing" (dex-iget src :self "wordSpacing" "F"))
    (java-set-field "typeface" (dex-iget-object src :self "typeface" "~Typeface;"))
    (java-set-field "align" (dex-iget-object src :self "align" "~Paint$Align;"))
    (java-set-field "shader" (dex-iget-object src :self "shader" "~Shader;"))
    (java-set-field "colorFilter" (dex-iget-object src :self "colorFilter" "~ColorFilter;"))
    (java-set-field "blend" (dex-iget-object src :self "blend" "~BlendMode;"))
    (java-set-field "xfermode" (dex-iget-object src :self "xfermode" "~Xfermode;"))
    (java-set-field "pathEffect" (dex-iget-object src :self "pathEffect" "~PathEffect;"))
    (java-set-field "maskFilter" (dex-iget-object src :self "maskFilter" "~MaskFilter;"))
    (java-set-field "shadowRadius" (dex-iget src :self "shadowRadius" "F"))
    (java-set-field "shadowDx" (dex-iget src :self "shadowDx" "F"))
    (java-set-field "shadowDy" (dex-iget src :self "shadowDy" "F"))
    (java-set-field "shadowColor" (dex-iget src :self "shadowColor" "I"))
    (java-set-field "locale" (dex-iget-object src :self "locale" "~Locale;"))
    (java-set-field "fontFeatures" (dex-iget-object src :self "fontFeatures" "~String;"))
    (java-set-field "fontVariations" (dex-iget-object src :self "fontVariations" "~String;"))
    (java-set-field "hinting" (dex-iget src :self "hinting" "I"))
    (java-set-field "startHyphen" (dex-iget src :self "startHyphen" "I"))
    (java-set-field "endHyphen" (dex-iget src :self "endHyphen" "I"))
    (java-set-field "elegantTextHeight" (dex-iget-boolean src :self "elegantTextHeight" "Z")))
  (:get "getFlags" "flags")
  (:set "setFlags" "flags" flags)
  (:get "getHinting" "hinting")
  (:set "setHinting" "hinting" mode)
  (:method "isAntiAlias" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "ANTI_ALIAS_FLAG"))))))
  (:method "setAntiAlias" "(Z)V" (aa) (:public) (java-self "flag" this (java-sget "ANTI_ALIAS_FLAG") aa))
  (:method "isDither" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "DITHER_FLAG"))))))
  (:method "setDither" "(Z)V" (dither) (:public) (java-self "flag" this (java-sget "DITHER_FLAG") dither))
  (:method "isLinearText" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "LINEAR_TEXT_FLAG"))))))
  (:method "setLinearText" "(Z)V" (linear-text) (:public)
    (java-self "flag" this (java-sget "LINEAR_TEXT_FLAG") linear-text))
  (:method "isSubpixelText" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "SUBPIXEL_TEXT_FLAG"))))))
  (:method "setSubpixelText" "(Z)V" (subpixel-text) (:public)
    (java-self "flag" this (java-sget "SUBPIXEL_TEXT_FLAG") subpixel-text))
  (:method "isUnderlineText" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "UNDERLINE_TEXT_FLAG"))))))
  (:method "setUnderlineText" "(Z)V" (underline-text) (:public)
    (java-self "flag" this (java-sget "UNDERLINE_TEXT_FLAG") underline-text))
  (:method "getUnderlinePosition" "()F" () (:public) (java-return (java-self "metric" this 5)))
  (:method "getUnderlineThickness" "()F" () (:public) (java-return (java-self "metric" this 6)))
  (:method "isStrikeThruText" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "STRIKE_THRU_TEXT_FLAG"))))))
  (:method "setStrikeThruText" "(Z)V" (strike-thru-text) (:public)
    (java-self "flag" this (java-sget "STRIKE_THRU_TEXT_FLAG") strike-thru-text))
  (:method "getStrikeThruPosition" "()F" () (:public)
    (java-return (dex-div-float (dex-neg-float (java-self "metric" this 7)) (dex-int-to-float 2))))
  (:method "getStrikeThruThickness" "()F" () (:public) (java-return (java-self "metric" this 6)))
  (:method "isFakeBoldText" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "FAKE_BOLD_TEXT_FLAG"))))))
  (:method "setFakeBoldText" "(Z)V" (fake-bold-text) (:public)
    (java-self "flag" this (java-sget "FAKE_BOLD_TEXT_FLAG") fake-bold-text))
  (:method "isFilterBitmap" "()Z" () (:public :final)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "FILTER_BITMAP_FLAG"))))))
  (:method "setFilterBitmap" "(Z)V" (filter) (:public)
    (java-self "flag" this (java-sget "FILTER_BITMAP_FLAG") filter))
  (:method "flag" "(IZ)V" (f on) (:private)
    (java-set-field "flags" (if (dex-if-nez on)
                              (dex-or-int (java-field "flags") f)
                              (dex-and-int (java-field "flags") (dex-not-int f)))))
  (:get "getStyle" "style")
  (:set "setStyle" "style" style)
  (:get "getColor" "color")
  (:method "getColorLong" "()J" () (:public)
    (java-return (dex-invoke-static "~Color;" "pack" "(I)J" (java-field "color"))))
  (:set "setColor" "color" color)
  (:method "setColor" "(J)V" (color) (:public)
    (java-set-field "color" (dex-invoke-static "~Color;" "toArgb" "(J)I" color)))
  (:method "getAlpha" "()I" () (:public) (java-return (dex-ushr-int (java-field "color") 24)))
  (:method "setAlpha" "(I)V" (a) (:public)
    (java-set-field "color" (dex-or-int (dex-and-int (java-field "color") 16777215)
                              (dex-shl-int (dex-and-int a 255) 24))))
  (:method "setARGB" "(IIII)V" (a r g b) (:public)
    (dex-invoke-virtual this :self "setColor" "(I)V"
      (dex-or-int (dex-or-int (dex-or-int (dex-shl-int a 24) (dex-shl-int r 16)) (dex-shl-int g 8)) b)))
  (:get "getStrokeWidth" "strokeWidth")
  (:method "setStrokeWidth" "(F)V" (width) (:public)
    (when (dex-if-gez (dex-cmpl-float width (dex-int-to-float 0))) (java-set-field "strokeWidth" width)))
  (:get "getStrokeMiter" "miter")
  (:method "setStrokeMiter" "(F)V" (miter) (:public)
    (when (dex-if-gez (dex-cmpl-float miter (dex-int-to-float 0))) (java-set-field "miter" miter)))
  (:get "getStrokeCap" "cap")
  (:set "setStrokeCap" "cap" cap)
  (:get "getStrokeJoin" "join")
  (:set "setStrokeJoin" "join" join)
  (:method "getFillPath" "(~Path;~Path;)Z" (src dst) (:public)
    (dex-invoke-virtual dst "~Path;" "set" "(~Path;)V" src)
    (java-return 1))
  (:get "getShader" "shader")
  (:method "setShader" "(~Shader;)~Shader;" (shader) (:public)
    (java-set-field "shader" shader)
    (java-return shader))
  (:get "getColorFilter" "colorFilter")
  (:method "setColorFilter" "(~ColorFilter;)~ColorFilter;" (filter) (:public)
    (java-set-field "colorFilter" filter)
    (java-return filter))
  (:get "getXfermode" "xfermode")
  (:method "setXfermode" "(~Xfermode;)~Xfermode;" (xfermode) (:public)
    (java-set-field "xfermode" xfermode)
    (java-set-field "blend" (if (dex-if-nez xfermode)
                              (dex-iget-object xfermode "~Xfermode;" "mode" "~BlendMode;")
                              0))
    (java-return xfermode))
  (:get "getBlendMode" "blend")
  (:method "setBlendMode" "(~BlendMode;)V" (blend-mode) (:public)
    (java-set-field "blend" blend-mode)
    (java-set-field "xfermode" 0))
  (:get "getPathEffect" "pathEffect")
  (:method "setPathEffect" "(~PathEffect;)~PathEffect;" (effect) (:public)
    (java-set-field "pathEffect" effect)
    (java-return effect))
  (:get "getMaskFilter" "maskFilter")
  (:method "setMaskFilter" "(~MaskFilter;)~MaskFilter;" (maskfilter) (:public)
    (java-set-field "maskFilter" maskfilter)
    (java-return maskfilter))
  (:get "getTypeface" "typeface")
  (:method "setTypeface" "(~Typeface;)~Typeface;" (typeface) (:public)
    (java-set-field "typeface" typeface)
    (java-return typeface))
  (:method "setShadowLayer" "(FFFI)V" (radius dx dy shadow-color) (:public)
    (java-set-field "shadowRadius" radius)
    (java-set-field "shadowDx" dx)
    (java-set-field "shadowDy" dy)
    (java-set-field "shadowColor" shadow-color))
  (:method "setShadowLayer" "(FFFJ)V" (radius dx dy shadow-color) (:public)
    (dex-invoke-virtual this :self "setShadowLayer" "(FFFI)V" radius dx dy
      (dex-invoke-static "~Color;" "toArgb" "(J)I" shadow-color)))
  (:method "clearShadowLayer" "()V" () (:public)
    (dex-invoke-virtual this :self "setShadowLayer" "(FFFI)V" (dex-int-to-float 0) (dex-int-to-float 0)
      (dex-int-to-float 0) 0))
  (:method "hasShadowLayer" "()Z" () (:public)
    (java-return (b2i (dex-if-gtz (dex-cmpl-float (java-field "shadowRadius") (dex-int-to-float 0))))))
  (:get "getShadowLayerRadius" "shadowRadius")
  (:get "getShadowLayerDx" "shadowDx")
  (:get "getShadowLayerDy" "shadowDy")
  (:get "getShadowLayerColor" "shadowColor")
  (:method "getShadowLayerColorLong" "()J" () (:public)
    (java-return (dex-invoke-static "~Color;" "pack" "(I)J" (java-field "shadowColor"))))
  (:get "getTextAlign" "align")
  (:set "setTextAlign" "align" align)
  (:get "getTextLocale" "locale")
  (:method "getTextLocales" "()~LocaleList;" () (:public)
    (java-return (java-new "~LocaleList;" "([~Locale;)V" (java-array "[~Locale;" (java-field "locale")))))
  (:method "setTextLocale" "(~Locale;)V" (locale) (:public)
    (when (dex-if-nez locale) (java-set-field "locale" locale)))
  (:method "setTextLocales" "(~LocaleList;)V" (locales) (:public)
    (when (and (dex-if-nez locales) (dex-if-gtz (dex-invoke-virtual locales "~LocaleList;" "size" "()I")))
      (java-set-field "locale" (dex-invoke-virtual locales "~LocaleList;" "get" "(I)~Locale;" 0))))
  (:get "isElegantTextHeight" "elegantTextHeight")
  (:set "setElegantTextHeight" "elegantTextHeight" elegant)
  (:get "getTextSize" "textSize")
  (:method "setTextSize" "(F)V" (text-size) (:public)
    (when (dex-if-gtz (dex-cmpl-float text-size (dex-int-to-float 0))) (java-set-field "textSize" text-size)))
  (:get "getTextScaleX" "textScaleX")
  (:set "setTextScaleX" "textScaleX" scale-x)
  (:get "getTextSkewX" "textSkewX")
  (:set "setTextSkewX" "textSkewX" skew-x)
  (:get "getLetterSpacing" "letterSpacing")
  (:set "setLetterSpacing" "letterSpacing" letter-spacing)
  (:get "getWordSpacing" "wordSpacing")
  (:set "setWordSpacing" "wordSpacing" word-spacing)
  (:get "getFontFeatureSettings" "fontFeatures")
  (:method "setFontFeatureSettings" "(~String;)V" (settings) (:public)
    (java-set-field "fontFeatures"
      (if (or (dex-if-eqz settings) (dex-if-nez (dex-invoke-virtual settings "~String;" "isEmpty" "()Z")))
        0
        settings)))
  (:get "getFontVariationSettings" "fontVariations")
  (:method "setFontVariationSettings" "(~String;)Z" (settings) (:public)
    (java-set-field "fontVariations" settings)
    (java-return 1))
  (:get "getStartHyphenEdit" "startHyphen")
  (:get "getEndHyphenEdit" "endHyphen")
  (:set "setStartHyphenEdit" "startHyphen" edit)
  (:set "setEndHyphenEdit" "endHyphen" edit)
  (:method "font" "()I" () (:public)
    (java-return (dex-invoke-virtual
                   (if (dex-if-nez (java-field "typeface"))
                     (java-field "typeface")
                     (dex-sget-object "~Typeface;" "DEFAULT" "~Typeface;")) "~Typeface;" "font" "()I")))
  (:method "fakeBold" "()Z" () (:public)
    (java-return (b2i (or
                        (dex-if-nez (java-self "isFakeBoldText" this))
                        (and
                          (dex-if-nez (java-field "typeface"))
                          (dex-if-ge
                            (dex-invoke-virtual (java-field "typeface") "~Typeface;" "getWeight" "()I") 600))))))
  (:method "skew" "()F" () (:public)
    (java-return (dex-add-float (java-field "textSkewX")
                   (if (and
                         (dex-if-nez (java-field "typeface"))
                         (dex-if-nez (dex-invoke-virtual (java-field "typeface") "~Typeface;" "isItalic" "()Z")))
                     (dex-neg-float (dex-const-float #x3E800000))
                     (dex-int-to-float 0)))))
  (:method "metric" "(I)F" (index) (:private)
    (let ((m (dex-new-array "[F" 9)))
      (dex-invoke-static "~Text;" "metrics" "(IF[F)V" (java-self "font" this) (java-field "textSize") m)
      (java-return (dex-aget m index))))
  (:method "ascent" "()F" () (:public) (java-return (java-self "metric" this 0)))
  (:method "descent" "()F" () (:public) (java-return (java-self "metric" this 1)))
  (:method "getFontSpacing" "()F" () (:public)
    (java-return (dex-invoke-virtual this :self "getFontMetrics" "(~Paint$FontMetrics;)F" 0)))
  (:method "getFontMetrics" "(~Paint$FontMetrics;)F" (metrics) (:public)
    (let ((m (dex-new-array "[F" 9)))
      (dex-invoke-static "~Text;" "metrics" "(IF[F)V" (java-self "font" this) (java-field "textSize") m)
      (when (dex-if-nez metrics)
        (progn
          (dex-iput metrics "~Paint$FontMetrics;" "ascent" "F" (dex-aget m 0))
          (dex-iput metrics "~Paint$FontMetrics;" "descent" "F" (dex-aget m 1))
          (dex-iput metrics "~Paint$FontMetrics;" "leading" "F" (dex-aget m 2))
          (dex-iput metrics "~Paint$FontMetrics;" "top" "F" (dex-aget m 3))
          (dex-iput metrics "~Paint$FontMetrics;" "bottom" "F" (dex-aget m 4))))
      (java-return (dex-add-float (dex-sub-float (dex-aget m 1) (dex-aget m 0)) (dex-aget m 2)))))
  (:method "getFontMetrics" "()~Paint$FontMetrics;" () (:public)
    (let ((fm (java-new "~Paint$FontMetrics;" "()V")))
      (dex-invoke-virtual this :self "getFontMetrics" "(~Paint$FontMetrics;)F" fm)
      (java-return fm)))
  (:method "getFontMetricsForLocale" "(~Paint$FontMetrics;)V" (metrics) (:public)
    (dex-invoke-virtual this :self "getFontMetrics" "(~Paint$FontMetrics;)F" metrics))
  (:method "getFontMetricsInt" "(~Paint$FontMetricsInt;)I" (fmi) (:public)
    (let ((m (dex-new-array "[F" 9)))
      (dex-invoke-static "~Text;" "metrics" "(IF[F)V" (java-self "font" this) (java-field "textSize") m)
      (when (dex-if-nez fmi)
        (progn
          (dex-iput fmi "~Paint$FontMetricsInt;" "ascent" "I"
            (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D" (dex-float-to-double (dex-aget m 0)))))
          (dex-iput fmi "~Paint$FontMetricsInt;" "descent" "I"
            (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D" (dex-float-to-double (dex-aget m 1)))))
          (dex-iput fmi "~Paint$FontMetricsInt;" "leading" "I"
            (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D" (dex-float-to-double (dex-aget m 2)))))
          (dex-iput fmi "~Paint$FontMetricsInt;" "top" "I"
            (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D" (dex-float-to-double (dex-aget m 3)))))
          (dex-iput fmi "~Paint$FontMetricsInt;" "bottom" "I"
            (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D" (dex-float-to-double (dex-aget m 4)))))))
      (java-return (dex-add-int
                     (dex-sub-int
                       (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                            (dex-float-to-double (dex-aget m 1))))
                       (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                                            (dex-float-to-double (dex-aget m 0)))))
                     (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                          (dex-float-to-double (dex-aget m 2))))))))
  (:method "getFontMetricsInt" "()~Paint$FontMetricsInt;" () (:public)
    (let ((fm (java-new "~Paint$FontMetricsInt;" "()V")))
      (dex-invoke-virtual this :self "getFontMetricsInt" "(~Paint$FontMetricsInt;)I" fm)
      (java-return fm)))
  (:method "getFontMetricsInt" "(~CharSequence;IIIIZ~Paint$FontMetricsInt;)V"
      (text start count context-start context-count is-rtl out-metrics) (:public)
    (dex-invoke-virtual this :self "getFontMetricsInt" "(~Paint$FontMetricsInt;)I" out-metrics))
  (:method "getFontMetricsInt" "([CIIIIZ~Paint$FontMetricsInt;)V"
      (text start count context-start context-count is-rtl out-metrics) (:public)
    (dex-invoke-virtual this :self "getFontMetricsInt" "(~Paint$FontMetricsInt;)I" out-metrics))
  (:method "run" "([CIIIIZ[FI)F" (text start count ctx-start ctx-end rtl advances adv-index) (:public)
    (when (dex-if-lez count) (java-return (dex-int-to-float 0)))
    (let ((total (dex-new-array "[F" 1)))
      (let ((adv (if (dex-if-nez advances) (dex-new-array "[F" count) 0)))
        (dex-invoke-static "~Text;" "shape" "(IFFF[CIIIIZ[I[F[F[F)I" (java-self "font" this)
          (java-field "textSize") (java-field "textScaleX") (java-field "letterSpacing") text start count
          ctx-start ctx-end rtl 0 0 adv total)
        (when (dex-if-nez advances)
          (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" adv 0 advances adv-index count))
        (java-return (dex-aget total 0)))))
  (:method "chars" "(~CharSequence;II)[C" (text start end) (:private :static)
    (let ((c (dex-new-array "[C" (dex-sub-int end start))))
      (dex-invoke-static "~TextUtils;" "getChars" "(~CharSequence;II[CI)V" text start end c 0)
      (java-return c)))
  (:method "measureText" "([CII)F" (text index count) (:public)
    (java-return (java-self "run" this text index count index (dex-add-int index count) 0 0 0)))
  (:method "measureText" "(~String;II)F" (text start end) (:public)
    (java-return (dex-invoke-virtual this :self "measureText" "([CII)F" (java-static "chars" text start end) 0
                   (dex-sub-int end start))))
  (:method "measureText" "(~String;)F" (text) (:public)
    (java-return (dex-invoke-virtual this :self "measureText" "(~String;II)F" text 0
                   (dex-invoke-virtual text "~String;" "length" "()I"))))
  (:method "measureText" "(~CharSequence;II)F" (text start end) (:public)
    (java-return (dex-invoke-virtual this :self "measureText" "([CII)F" (java-static "chars" text start end) 0
                   (dex-sub-int end start))))
  (:method "getTextWidths" "([CII[F)I" (text index count widths) (:public)
    (java-self "run" this text index count index (dex-add-int index count) 0 widths 0)
    (java-return count))
  (:method "getTextWidths" "(~CharSequence;II[F)I" (text start end widths) (:public)
    (java-return (dex-invoke-virtual this :self "getTextWidths" "([CII[F)I"
                   (java-static "chars" text start end) 0 (dex-sub-int end start) widths)))
  (:method "getTextWidths" "(~String;II[F)I" (text start end widths) (:public)
    (java-return (dex-invoke-virtual this :self "getTextWidths" "([CII[F)I"
                   (java-static "chars" text start end) 0 (dex-sub-int end start) widths)))
  (:method "getTextWidths" "(~String;[F)I" (text widths) (:public)
    (java-return (dex-invoke-virtual this :self "getTextWidths" "(~String;II[F)I" text 0
                   (dex-invoke-virtual text "~String;" "length" "()I") widths)))
  (:method "getTextRunAdvances" "([CIIIIZ[FI)F"
      (chars index count context-index context-count is-rtl advances advances-index) (:public)
    (java-return (java-self "run" this chars index count context-index
                   (dex-add-int context-index context-count) is-rtl advances advances-index)))
  (:method "getTextRunAdvances" "(~CharSequence;IIIIZ[FI)F"
      (text start end context-start context-end is-rtl advances advances-index) (:public)
    (let ((c (java-static "chars" text context-start context-end)))
      (java-return (java-self "run" this c (dex-sub-int start context-start) (dex-sub-int end start) 0
                     (dex-array-length c) is-rtl advances advances-index))))
  (:method "getRunAdvance" "([CIIIIZI)F" (text start end context-start context-end is-rtl offset) (:public)
    (when (dex-if-le offset start) (java-return (dex-int-to-float 0)))
    (let ((adv (dex-new-array "[F" (dex-sub-int end start))))
      (java-self "run" this text start (dex-sub-int end start) context-start context-end is-rtl adv 0)
      (let ((sum (dex-int-to-float 0)))
        (let* ((i 0))
          (java-loop ((and (dex-if-lt i (dex-sub-int offset start)) (dex-if-lt i (dex-array-length adv)))
                      (setq i (dex-add-int i 1)))
            (setq sum (dex-add-float sum (dex-aget adv i)))))
        (java-return sum))))
  (:method "getRunAdvance" "(~CharSequence;IIIIZI)F" (text start end context-start context-end is-rtl offset)
      (:public)
    (let ((c (java-static "chars" text context-start context-end)))
      (java-return (dex-invoke-virtual this :self "getRunAdvance" "([CIIIIZI)F" c
                     (dex-sub-int start context-start) (dex-sub-int end context-start) 0 (dex-array-length c)
                     is-rtl (dex-sub-int offset context-start)))))
  (:method "getRunCharacterAdvance" "([CIIIIZI[FI)F"
      (text start end context-start context-end is-rtl offset advances advances-index) (:public)
    (when (dex-if-nez advances)
      (java-self "run" this text start (dex-sub-int end start) context-start context-end is-rtl advances
        advances-index))
    (java-return (dex-invoke-virtual this :self "getRunAdvance" "([CIIIIZI)F" text start end context-start
                   context-end is-rtl offset)))
  (:method "getOffsetForAdvance" "([CIIIIZF)I" (text start end context-start context-end is-rtl advance)
      (:public)
    (let ((adv (dex-new-array "[F" (dex-sub-int end start))))
      (java-self "run" this text start (dex-sub-int end start) context-start context-end is-rtl adv 0)
      (let ((sum (dex-int-to-float 0)))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-array-length adv)) (setq i (dex-add-int i 1)))
            (when (dex-if-gtz (dex-cmpl-float
                                (dex-add-float sum (dex-div-float (dex-aget adv i) (dex-int-to-float 2)))
                                advance))
              (java-return (dex-add-int start i)))
            (setq sum (dex-add-float sum (dex-aget adv i)))))
        (java-return end))))
  (:method "getOffsetForAdvance" "(~CharSequence;IIIIZF)I"
      (text start end context-start context-end is-rtl advance) (:public)
    (let ((c (java-static "chars" text context-start context-end)))
      (java-return (dex-add-int context-start
                     (dex-invoke-virtual this :self "getOffsetForAdvance" "([CIIIIZF)I" c
                       (dex-sub-int start context-start) (dex-sub-int end context-start) 0
                       (dex-array-length c) is-rtl advance)))))
  (:method "getTextRunCursor" "([CIIZII)I" (text context-start context-length is-rtl offset cursor-opt)
      (:public)
    (let ((end (dex-add-int context-start context-length)))
      (block break-1
        (let ((%switch-2 cursor-opt))
          (tagbody
            (dex-sparse-switch %switch-2 ((0) case-3) ((2) case-4) (:default case-5))
            case-3
            (java-return (dex-invoke-static "~Math;" "min" "(II)I" (dex-add-int offset 1) end))
            case-4
            (java-return (dex-invoke-static "~Math;" "max" "(II)I" (dex-sub-int offset 1) context-start))
            case-5
            (java-return offset))))))
  (:method "getTextRunCursor" "(~CharSequence;IIZII)I"
      (text context-start context-end is-rtl offset cursor-opt) (:public)
    (java-return (dex-invoke-virtual this :self "getTextRunCursor" "([CIIZII)I"
                   (java-static "chars" text 0 (dex-invoke-interface text "~CharSequence;" "length" "()I"))
                   context-start (dex-sub-int context-end context-start) is-rtl offset cursor-opt)))
  (:method "breakText" "([CIIF[F)I" (text index count max-width measured-width) (:public)
    (let ((back (b2i (dex-if-ltz count))))
      (let ((n (dex-invoke-static "~Math;" "abs" "(I)I" count)))
        (let ((adv (dex-new-array "[F" n)))
          (java-self "run" this text (if (dex-if-nez back) (dex-add-int (dex-sub-int index n) 1) index) n 0
            (dex-array-length text) 0 adv 0)
          (let ((sum (dex-int-to-float 0)))
            (let ((i 0))
              (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
                (let ((a (dex-aget adv (if (dex-if-nez back) (dex-sub-int (dex-sub-int n 1) i) i))))
                  (when (dex-if-gtz (dex-cmpl-float (dex-add-float sum a) max-width)) (return-from break))
                  (setq sum (dex-add-float sum a))))
              (when (dex-if-nez measured-width)
                (let* ((%array-4 measured-width) (%index-5 0)) (dex-aput %array-4 %index-5 sum)))
              (java-return i)))))))
  (:method "breakText" "(~CharSequence;IIZF[F)I" (text start end measure-forwards max-width measured-width)
      (:public)
    (let ((c (java-static "chars" text start end)))
      (java-return (dex-invoke-virtual this :self "breakText" "([CIIF[F)I" c
                     (if (dex-if-nez measure-forwards) 0 (dex-sub-int (dex-array-length c) 1))
                     (if (dex-if-nez measure-forwards)
                       (dex-array-length c)
                       (dex-neg-int (dex-array-length c))) max-width measured-width))))
  (:method "breakText" "(~String;ZF[F)I" (text measure-forwards max-width measured-width) (:public)
    (java-return (dex-invoke-virtual this :self "breakText" "(~CharSequence;IIZF[F)I" text 0
                   (dex-invoke-virtual text "~String;" "length" "()I") measure-forwards max-width
                   measured-width)))
  (:method "getTextBounds" "([CII~Rect;)V" (text index count bounds) (:public)
    (when (dex-if-lez count) (progn (dex-invoke-virtual bounds "~Rect;" "setEmpty" "()V") (java-return)))
    (let ((glyphs (dex-new-array "[I" (dex-mul-int count 2))))
      (let ((pos (dex-new-array "[F" (dex-mul-int count 4))))
        (let ((total (dex-new-array "[F" 1)))
          (let ((n (dex-invoke-static "~Text;" "shape" "(IFFF[CIIIIZ[I[F[F[F)I" (java-self "font" this)
                     (java-field "textSize") (java-field "textScaleX") (java-field "letterSpacing") text index
                     count index (dex-add-int index count) 0 glyphs pos 0 total)))
            (when (dex-if-gt n (dex-array-length glyphs))
              (progn
                (setq glyphs (dex-new-array "[I" n))
                (setq pos (dex-new-array "[F" (dex-mul-int 2 n)))
                (dex-invoke-static "~Text;" "shape" "(IFFF[CIIIIZ[I[F[F[F)I" (java-self "font" this)
                  (java-field "textSize") (java-field "textScaleX") (java-field "letterSpacing") text index
                  count index (dex-add-int index count) 0 glyphs pos 0 total)))
            (let ((b (dex-new-array "[F" 4)))
              (dex-invoke-static "~Text;" "bounds" "(IF[I[FI[F)V" (java-self "font" this)
                (java-field "textSize") glyphs pos n b)
              (dex-invoke-virtual bounds "~Rect;" "set" "(IIII)V"
                (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                                     (dex-float-to-double (dex-aget b 0))))
                (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                                     (dex-float-to-double (dex-aget b 1))))
                (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                     (dex-float-to-double (dex-aget b 2))))
                (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                     (dex-float-to-double (dex-aget b 3)))))))))))
  (:method "getTextBounds" "(~String;II~Rect;)V" (text start end bounds) (:public)
    (dex-invoke-virtual this :self "getTextBounds" "([CII~Rect;)V" (java-static "chars" text start end) 0
      (dex-sub-int end start) bounds))
  (:method "getTextBounds" "(~CharSequence;II~Rect;)V" (text start end bounds) (:public)
    (dex-invoke-virtual this :self "getTextBounds" "([CII~Rect;)V" (java-static "chars" text start end) 0
      (dex-sub-int end start) bounds))
  (:method "getTextPath" "([CIIFF~Path;)V" (text index count x y path) (:public)
    (let ((r (java-new "~Rect;" "()V")))
      (dex-invoke-virtual this :self "getTextBounds" "([CII~Rect;)V" text index count r)
      (dex-invoke-virtual r "~Rect;" "offset" "(II)V" (dex-float-to-int x) (dex-float-to-int y))
      (dex-invoke-virtual path "~Path;" "addRect" "(~RectF;~Path$Direction;)V"
        (java-new "~RectF;" "(~Rect;)V" r) (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))))
  (:method "getTextPath" "(~String;IIFF~Path;)V" (text start end x y path) (:public)
    (dex-invoke-virtual this :self "getTextPath" "([CIIFF~Path;)V" (java-static "chars" text start end) 0
      (dex-sub-int end start) x y path))
  (:method "hasGlyph" "(~String;)Z" (string) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual string "~String;" "length" "()I")))
        (let ((cp (dex-invoke-virtual string "~String;" "codePointAt" "(I)I" i)))
          (when (not (dex-if-nez (dex-invoke-static "~Text;" "hasGlyph" "(II)Z" (java-self "font" this) cp)))
            (java-return 0))
          (setq i (dex-add-int i (dex-invoke-static "~Character;" "charCount" "(I)I" cp))))))
    (java-return 1))
  (:method "getUnderlinePositionInternal" "()F" () (:public) (java-return (java-self "metric" this 5)))
  (:method "write" "(~DisplayList$Writer;)V" (w) (:public)
    (dex-invoke-virtual w "~DisplayList$Writer;" "i32" "(I)V" (java-field "color"))
    (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
      (dex-invoke-virtual (java-field "style") "~Paint$Style;" "ordinal" "()I"))
    (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
      (dex-invoke-virtual (java-field "cap") "~Paint$Cap;" "ordinal" "()I"))
    (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
      (dex-invoke-virtual (java-field "join") "~Paint$Join;" "ordinal" "()I"))
    (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" (dex-and-int (java-field "flags") 255))
    (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V" (java-field "strokeWidth"))
    (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V" (java-field "miter"))
    (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
      (if (dex-if-nez (java-field "blend"))
        (dex-invoke-virtual (java-field "blend") "~BlendMode;" "skia" "()I")
        (dex-invoke-virtual (dex-sget-object "~BlendMode;" "SRC_OVER" "~BlendMode;") "~BlendMode;" "skia"
          "()I")))
    (let ((s (if (and
                   (dex-if-nez (java-field "shader"))
                   (dex-if-nez (dex-iget (java-field "shader") "~Shader;" "kind" "I")))
               (java-field "shader")
               0)))
      (let ((f (if (and
                     (dex-if-nez (java-field "colorFilter"))
                     (dex-if-nez (dex-iget (java-field "colorFilter") "~ColorFilter;" "kind" "I")))
                 (java-field "colorFilter")
                 0)))
        (let ((dash (if (dex-if-nez (java-field "pathEffect"))
                      (dex-iget-object (java-field "pathEffect") "~PathEffect;" "intervals" "[F")
                      0)))
          (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
            (if (dex-if-nez s) (dex-iget s "~Shader;" "kind" "I") 0))
          (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
            (if (dex-if-nez f) (dex-iget f "~ColorFilter;" "kind" "I") 0))
          (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
            (if (dex-if-nez dash) (dex-array-length dash) 0))
          (when (dex-if-nez s)
            (progn
              (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
                (dex-invoke-virtual (dex-iget-object s "~Shader;" "tile" "~Shader$TileMode;")
                  "~Shader$TileMode;" "ordinal" "()I"))
              (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
                (dex-invoke-virtual (dex-iget-object s "~Shader;" "tileY" "~Shader$TileMode;")
                  "~Shader$TileMode;" "ordinal" "()I"))
              (dex-invoke-virtual w "~DisplayList$Writer;" "u16" "(I)V"
                (dex-array-length (dex-iget-object s "~Shader;" "colors" "[I")))
              (let* ((i 0))
                (java-loop ((dex-if-lt i 6) (setq i (dex-add-int i 1)))
                  (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V"
                    (if (dex-if-lt i (dex-array-length (dex-iget-object s "~Shader;" "points" "[F")))
                      (dex-aget (dex-iget-object s "~Shader;" "points" "[F") i)
                      (dex-int-to-float 0)))))
              (java-for-each (v "[F" (dex-invoke-virtual
                                       (dex-invoke-virtual s "~Shader;" "localMatrix" "()~Matrix;") "~Matrix;"
                                       "values" "()[F"))
                (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V" v))
              (java-for-each (c "[I" (dex-iget-object s "~Shader;" "colors" "[I"))
                (dex-invoke-virtual w "~DisplayList$Writer;" "i32" "(I)V" c))
              (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
                (if (dex-if-nez (dex-iget-object s "~Shader;" "positions" "[F")) 1 0))
              (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" 0)
              (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" 0)
              (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" 0)
              (when (dex-if-nez (dex-iget-object s "~Shader;" "positions" "[F"))
                (let* ((i-2 0))
                  (java-loop ((dex-if-lt i-2 (dex-array-length (dex-iget-object s "~Shader;" "colors" "[I")))
                              (setq i-2 (dex-add-int i-2 1)))
                    (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V"
                      (if (dex-if-lt i-2 (dex-array-length (dex-iget-object s "~Shader;" "positions" "[F")))
                        (dex-aget (dex-iget-object s "~Shader;" "positions" "[F") i-2)
                        (dex-int-to-float 1))))))
              (dex-invoke-virtual w "~DisplayList$Writer;" "i32" "(I)V"
                (if (dex-if-nez (dex-iget-object s "~Shader;" "bitmap" "~Bitmap;"))
                  (dex-invoke-virtual (dex-iget-object s "~Shader;" "bitmap" "~Bitmap;") "~Bitmap;" "id" "()I")
                  0))))
          (when (dex-if-nez f)
            (if (dex-if-eq (dex-iget f "~ColorFilter;" "kind" "I") 1)
              (progn
                (dex-invoke-virtual w "~DisplayList$Writer;" "i32" "(I)V"
                  (dex-iget f "~ColorFilter;" "color" "I"))
                (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
                  (dex-invoke-virtual (dex-iget-object f "~ColorFilter;" "mode" "~BlendMode;") "~BlendMode;"
                    "skia" "()I"))
                (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" 0)
                (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" 0)
                (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V" 0))
              (let* ((i-3 0))
                (java-loop ((dex-if-lt i-3 20) (setq i-3 (dex-add-int i-3 1)))
                  (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V"
                    (dex-aget (dex-iget-object f "~ColorFilter;" "matrix" "[F") i-3))))))
          (when (dex-if-nez dash)
            (progn
              (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V"
                (dex-iget (java-field "pathEffect") "~PathEffect;" "phase" "F"))
              (java-for-each (v-2 "[F" dash) (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V" v-2))))))))
  (:method "nothingToDraw" "()Z" () (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (dex-if-eqz (dex-ushr-int (java-field "color") 24))
                            (dex-if-eqz (java-field "shader")))
                          (dex-if-eqz (java-field "colorFilter")))
                        (or
                          (or
                            (or
                              (dex-if-eqz (java-field "blend"))
                              (dex-if-eq (java-field "blend")
                                (dex-sget-object "~BlendMode;" "SRC_OVER" "~BlendMode;")))
                            (dex-if-eq (java-field "blend")
                              (dex-sget-object "~BlendMode;" "DST" "~BlendMode;")))
                          (dex-if-eq (java-field "blend")
                            (dex-sget-object "~BlendMode;" "DST_OVER" "~BlendMode;"))))))))
(java-class "~Paint$Style;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Paint;")
  (:enums "FILL" "STROKE" "FILL_AND_STROKE")
  (:field "$VALUES" "[~Paint$Style;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "FILL" :self (java-new :self "(~String;I)V" (dex-const-string "FILL") 0))
    (dex-sput-object :self "STROKE" :self (java-new :self "(~String;I)V" (dex-const-string "STROKE") 1))
    (dex-sput-object :self "FILL_AND_STROKE"
      :self (java-new :self "(~String;I)V" (dex-const-string "FILL_AND_STROKE") 2))
    (let ((%values (dex-new-array "[~Paint$Style;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "FILL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "STROKE" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "FILL_AND_STROKE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Paint$Cap;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Paint;")
  (:enums "BUTT" "ROUND" "SQUARE")
  (:field "$VALUES" "[~Paint$Cap;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "BUTT" :self (java-new :self "(~String;I)V" (dex-const-string "BUTT") 0))
    (dex-sput-object :self "ROUND" :self (java-new :self "(~String;I)V" (dex-const-string "ROUND") 1))
    (dex-sput-object :self "SQUARE" :self (java-new :self "(~String;I)V" (dex-const-string "SQUARE") 2))
    (let ((%values (dex-new-array "[~Paint$Cap;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "BUTT" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "ROUND" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "SQUARE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Paint$Join;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Paint;")
  (:enums "MITER" "ROUND" "BEVEL")
  (:field "$VALUES" "[~Paint$Join;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "MITER" :self (java-new :self "(~String;I)V" (dex-const-string "MITER") 0))
    (dex-sput-object :self "ROUND" :self (java-new :self "(~String;I)V" (dex-const-string "ROUND") 1))
    (dex-sput-object :self "BEVEL" :self (java-new :self "(~String;I)V" (dex-const-string "BEVEL") 2))
    (let ((%values (dex-new-array "[~Paint$Join;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "MITER" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "ROUND" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "BEVEL" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Paint$Align;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Paint;")
  (:enums "LEFT" "CENTER" "RIGHT")
  (:field "$VALUES" "[~Paint$Align;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "LEFT" :self (java-new :self "(~String;I)V" (dex-const-string "LEFT") 0))
    (dex-sput-object :self "CENTER" :self (java-new :self "(~String;I)V" (dex-const-string "CENTER") 1))
    (dex-sput-object :self "RIGHT" :self (java-new :self "(~String;I)V" (dex-const-string "RIGHT") 2))
    (let ((%values (dex-new-array "[~Paint$Align;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "LEFT" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "CENTER" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "RIGHT" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Paint$FontMetrics;"
  (:super "~Object;" :access (:public :static) :source t :outer "~Paint;")
  (:fields "F" (:public) "top" "ascent" "descent" "bottom" "leading")
  (:super-init "()V" ()))
(java-class "~Paint$FontMetricsInt;"
  (:super "~Object;" :access (:public :static) :source t :outer "~Paint;")
  (:fields "I" (:public) "top" "ascent" "descent" "bottom" "leading")
  (:super-init "()V" ())
  (:method "set" "(~Paint$FontMetricsInt;)V" (o) (:public)
    (java-set-field "top" (dex-iget o :self "top" "I"))
    (java-set-field "ascent" (dex-iget o :self "ascent" "I"))
    (java-set-field "descent" (dex-iget o :self "descent" "I"))
    (java-set-field "bottom" (dex-iget o :self "bottom" "I"))
    (java-set-field "leading" (dex-iget o :self "leading" "I")))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "FontMetricsInt: top=" ("I" (java-field "top")) " ascent="
                   ("I" (java-field "ascent")) " descent=" ("I" (java-field "descent")) " bottom="
                   ("I" (java-field "bottom")) " leading=" ("I" (java-field "leading"))))))
(java-class "Landroid/graphics/PaintFlagsDrawFilter;"
  (:super "~DrawFilter;" :access (:public) :source t)
  (:method "<init>" "(II)V" (clear-bits set-bits) (:public :constructor)
    (dex-invoke-direct this "~DrawFilter;" "<init>" "()V")))
(java-class "~Path;"
  (:super "~Object;" :access (:public) :source t)
  (:field "MOVE" "B" (:public :static :final) 0)
  (:field "LINE" "B" (:public :static :final) 1)
  (:field "QUAD" "B" (:public :static :final) 2)
  (:field "CUBIC" "B" (:public :static :final) 3)
  (:field "CLOSE" "B" (:public :static :final) 4)
  (:field "KAPPA" "F" (:private :static :final) (dex-const-float #x3F0D6289))
  (:field "verbs" "[B")
  (:field "points" "[F")
  (:field "verbCount" "I")
  (:field "pointCount" "I")
  (:field "fill" "~Path$FillType;" (:private))
  (:fields "F" (:private) "lastX" "lastY" "startX" "startY")
  (:field "open" "Z" (:private))
  (:field "generation" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "verbs" (dex-new-array "[B" 16))
    (java-set-field "points" (dex-new-array "[F" 32))
    (java-set-field "fill" (dex-sget-object "~Path$FillType;" "WINDING" "~Path$FillType;")))
  (:method "<init>" "(~Path;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "verbs" (dex-new-array "[B" 16))
    (java-set-field "points" (dex-new-array "[F" 32))
    (java-set-field "fill" (dex-sget-object "~Path$FillType;" "WINDING" "~Path$FillType;"))
    (when (dex-if-nez src) (java-self "set" this src)))
  (:get "generation" "generation")
  (:get "verbCount" "verbCount")
  (:get "verbs" "verbs")
  (:get "points" "points")
  (:get "pointCount" "pointCount")
  (:method "reset" "()V" () (:public)
    (java-set-field "verbCount" (let ((%value-1 0)) (java-set-field "pointCount" %value-1) %value-1))
    (java-set-field "fill" (dex-sget-object "~Path$FillType;" "WINDING" "~Path$FillType;"))
    (java-set-field "open" 0)
    (java-set-field "lastX" (let ((%value-4 (let ((%value-3 (let ((%value-2 (dex-int-to-float 0)))
                                                              (java-set-field "startY" %value-2)
                                                              %value-2)))
                                              (java-set-field "startX" %value-3)
                                              %value-3)))
                              (java-set-field "lastY" %value-4)
                              %value-4))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "rewind" "()V" () (:public) (java-self "reset" this))
  (:method "set" "(~Path;)V" (src) (:public)
    (when (dex-if-eq src this) (java-return))
    (java-set-field "verbs" (dex-invoke-static "~Arrays;" "copyOf" "([BI)[B"
                              (dex-iget-object src :self "verbs" "[B")
                              (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget src :self "verbCount" "I")
                                16)))
    (java-set-field "points" (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F"
                               (dex-iget-object src :self "points" "[F")
                               (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget src :self "pointCount" "I")
                                 32)))
    (java-set-field "verbCount" (dex-iget src :self "verbCount" "I"))
    (java-set-field "pointCount" (dex-iget src :self "pointCount" "I"))
    (java-set-field "fill" (dex-iget-object src :self "fill" "~Path$FillType;"))
    (java-set-field "lastX" (dex-iget src :self "lastX" "F"))
    (java-set-field "lastY" (dex-iget src :self "lastY" "F"))
    (java-set-field "startX" (dex-iget src :self "startX" "F"))
    (java-set-field "startY" (dex-iget src :self "startY" "F"))
    (java-set-field "open" (dex-iget-boolean src :self "open" "Z"))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "isEmpty" "()Z" () (:public) (java-return (b2i (dex-if-eqz (java-field "verbCount")))))
  (:method "isInverseFillType" "()Z" () (:public)
    (java-return (b2i (or
                        (dex-if-eq (java-field "fill")
                          (dex-sget-object "~Path$FillType;" "INVERSE_WINDING" "~Path$FillType;"))
                        (dex-if-eq (java-field "fill")
                          (dex-sget-object "~Path$FillType;" "INVERSE_EVEN_ODD" "~Path$FillType;"))))))
  (:method "toggleInverseFillType" "()V" () (:public)
    (java-set-field "fill" (dex-aget-object
                             (dex-invoke-static "~Path$FillType;" "values" "()[~Path$FillType;")
                             (dex-xor-int
                               (dex-invoke-virtual (java-field "fill") "~Path$FillType;" "ordinal" "()I") 2)))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:get "getFillType" "fill")
  (:method "setFillType" "(~Path$FillType;)V" (ft) (:public)
    (java-set-field "fill" ft)
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "isRect" "(~RectF;)Z" (rect) (:public) (java-return 0))
  (:method "incReserve" "(I)V" (extra-pt-count) (:public)
    (java-self "ensure" this 1 (dex-mul-int 2 extra-pt-count)))
  (:method "isConvex" "()Z" () (:public)
    (let ((moves 0))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (java-field "verbCount")) (setq i (dex-add-int i 1)))
          (when (dex-if-eq (dex-aget-byte (java-field "verbs") i) (java-sget "MOVE"))
            (setq moves (dex-add-int moves 1)))))
      (when (dex-if-gt moves 1) (java-return 0))
      (let ((cross (dex-int-to-float 0)))
        (let ((n (dex-div-int (java-field "pointCount") 2)))
          (let* ((i-2 0))
            (java-loop ((dex-if-lt i-2 n) (setq i-2 (dex-add-int i-2 1)))
              (let ((ax (dex-sub-float
                          (dex-aget (java-field "points") (dex-mul-int 2 (dex-rem-int (dex-add-int i-2 1) n)))
                          (dex-aget (java-field "points") (dex-mul-int 2 i-2)))))
                (let ((ay (dex-sub-float
                            (dex-aget (java-field "points")
                              (dex-add-int (dex-mul-int 2 (dex-rem-int (dex-add-int i-2 1) n)) 1))
                            (dex-aget (java-field "points") (dex-add-int (dex-mul-int 2 i-2) 1)))))
                  (let ((bx (dex-sub-float
                              (dex-aget (java-field "points")
                                (dex-mul-int 2 (dex-rem-int (dex-add-int i-2 2) n)))
                              (dex-aget (java-field "points")
                                (dex-mul-int 2 (dex-rem-int (dex-add-int i-2 1) n))))))
                    (let ((by (dex-sub-float
                                (dex-aget (java-field "points")
                                  (dex-add-int (dex-mul-int 2 (dex-rem-int (dex-add-int i-2 2) n)) 1))
                                (dex-aget (java-field "points")
                                  (dex-add-int (dex-mul-int 2 (dex-rem-int (dex-add-int i-2 1) n)) 1)))))
                      (let ((c (dex-sub-float (dex-mul-float ax by) (dex-mul-float ay bx))))
                        (when (dex-if-nez (dex-cmpl-float c (dex-int-to-float 0)))
                          (progn
                            (when (and
                                    (dex-if-nez (dex-cmpl-float cross (dex-int-to-float 0)))
                                    (dex-if-nez (dex-cmpl-float (dex-invoke-static "~Math;" "signum" "(F)F" c)
                                                  (dex-invoke-static "~Math;" "signum" "(F)F" cross))))
                              (java-return 0))
                            (setq cross c))))))))))
          (java-return 1)))))
  (:method "ensure" "(II)V" (more-verbs more-floats) (:private)
    (when (dex-if-gt (dex-add-int (java-field "verbCount") more-verbs) (dex-array-length (java-field "verbs")))
      (java-set-field "verbs" (dex-invoke-static "~Arrays;" "copyOf" "([BI)[B" (java-field "verbs")
                                (dex-invoke-static "~Math;" "max" "(II)I"
                                  (dex-mul-int (dex-array-length (java-field "verbs")) 2)
                                  (dex-add-int (java-field "verbCount") more-verbs)))))
    (when (dex-if-gt (dex-add-int (java-field "pointCount") more-floats)
            (dex-array-length (java-field "points")))
      (java-set-field "points" (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" (java-field "points")
                                 (dex-invoke-static "~Math;" "max" "(II)I"
                                   (dex-mul-int (dex-array-length (java-field "points")) 2)
                                   (dex-add-int (java-field "pointCount") more-floats))))))
  (:method "verb" "(B)V" (v) (:private)
    (let* ((%array-1 (java-field "verbs"))
           (%index-2 (let* ((%old-3 (java-field "verbCount")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "verbCount" %new-4)
                       %old-3)))
      (dex-aput-byte %array-1 %index-2 v))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "point" "(FF)V" (x y) (:private)
    (let* ((%array-1 (java-field "points"))
           (%index-2 (let* ((%old-3 (java-field "pointCount")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "pointCount" %new-4)
                       %old-3)))
      (dex-aput %array-1 %index-2 x))
    (let* ((%array-5 (java-field "points"))
           (%index-6 (let* ((%old-7 (java-field "pointCount")) (%new-8 (dex-add-int %old-7 1)))
                       (java-set-field "pointCount" %new-8)
                       %old-7)))
      (dex-aput %array-5 %index-6 y))
    (java-set-field "lastX" x)
    (java-set-field "lastY" y))
  (:method "begin" "()V" () (:private)
    (when (not (dex-if-nez (java-field "open")))
      (java-self "moveTo" this (java-field "lastX") (java-field "lastY"))))
  (:method "moveTo" "(FF)V" (x y) (:public)
    (java-self "ensure" this 1 2)
    (if (and
          (dex-if-gtz (java-field "verbCount"))
          (dex-if-eq (dex-aget-byte (java-field "verbs") (dex-sub-int (java-field "verbCount") 1))
            (java-sget "MOVE")))
      (progn
        (let* ((%array-1 (java-field "points")) (%index-2 (dex-sub-int (java-field "pointCount") 2)))
          (dex-aput %array-1 %index-2 x))
        (let* ((%array-3 (java-field "points")) (%index-4 (dex-sub-int (java-field "pointCount") 1)))
          (dex-aput %array-3 %index-4 y))
        (java-set-field "lastX" x)
        (java-set-field "lastY" y)
        (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
      (progn (java-self "verb" this (java-sget "MOVE")) (java-self "point" this x y)))
    (java-set-field "startX" x)
    (java-set-field "startY" y)
    (java-set-field "open" 1))
  (:method "rMoveTo" "(FF)V" (dx dy) (:public)
    (java-self "moveTo" this (dex-add-float (java-field "lastX") dx) (dex-add-float (java-field "lastY") dy)))
  (:method "lineTo" "(FF)V" (x y) (:public)
    (java-self "begin" this)
    (java-self "ensure" this 1 2)
    (java-self "verb" this (java-sget "LINE"))
    (java-self "point" this x y))
  (:method "rLineTo" "(FF)V" (dx dy) (:public)
    (java-self "lineTo" this (dex-add-float (java-field "lastX") dx) (dex-add-float (java-field "lastY") dy)))
  (:method "quadTo" "(FFFF)V" (x1 y1 x2 y2) (:public)
    (java-self "begin" this)
    (java-self "ensure" this 1 4)
    (java-self "verb" this (java-sget "QUAD"))
    (let* ((%array-1 (java-field "points"))
           (%index-2 (let* ((%old-3 (java-field "pointCount")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "pointCount" %new-4)
                       %old-3)))
      (dex-aput %array-1 %index-2 x1))
    (let* ((%array-5 (java-field "points"))
           (%index-6 (let* ((%old-7 (java-field "pointCount")) (%new-8 (dex-add-int %old-7 1)))
                       (java-set-field "pointCount" %new-8)
                       %old-7)))
      (dex-aput %array-5 %index-6 y1))
    (java-self "point" this x2 y2))
  (:method "rQuadTo" "(FFFF)V" (dx1 dy1 dx2 dy2) (:public)
    (java-self "quadTo" this (dex-add-float (java-field "lastX") dx1) (dex-add-float (java-field "lastY") dy1)
      (dex-add-float (java-field "lastX") dx2) (dex-add-float (java-field "lastY") dy2)))
  (:method "conicTo" "(FFFFF)V" (x1 y1 x2 y2 weight) (:public)
    (let ((k (dex-div-float (dex-mul-float (dex-const-float #x40800000) weight)
               (dex-mul-float (dex-const-float #x40400000) (dex-add-float (dex-int-to-float 1) weight)))))
      (java-self "cubicTo" this
        (dex-add-float (java-field "lastX") (dex-mul-float k (dex-sub-float x1 (java-field "lastX"))))
        (dex-add-float (java-field "lastY") (dex-mul-float k (dex-sub-float y1 (java-field "lastY"))))
        (dex-add-float x2 (dex-mul-float k (dex-sub-float x1 x2)))
        (dex-add-float y2 (dex-mul-float k (dex-sub-float y1 y2))) x2 y2)))
  (:method "rConicTo" "(FFFFF)V" (dx1 dy1 dx2 dy2 weight) (:public)
    (java-self "conicTo" this (dex-add-float (java-field "lastX") dx1)
      (dex-add-float (java-field "lastY") dy1) (dex-add-float (java-field "lastX") dx2)
      (dex-add-float (java-field "lastY") dy2) weight))
  (:method "cubicTo" "(FFFFFF)V" (x1 y1 x2 y2 x3 y3) (:public)
    (java-self "begin" this)
    (java-self "ensure" this 1 6)
    (java-self "verb" this (java-sget "CUBIC"))
    (let* ((%array-1 (java-field "points"))
           (%index-2 (let* ((%old-3 (java-field "pointCount")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "pointCount" %new-4)
                       %old-3)))
      (dex-aput %array-1 %index-2 x1))
    (let* ((%array-5 (java-field "points"))
           (%index-6 (let* ((%old-7 (java-field "pointCount")) (%new-8 (dex-add-int %old-7 1)))
                       (java-set-field "pointCount" %new-8)
                       %old-7)))
      (dex-aput %array-5 %index-6 y1))
    (let* ((%array-9 (java-field "points"))
           (%index-10 (let* ((%old-11 (java-field "pointCount")) (%new-12 (dex-add-int %old-11 1)))
                        (java-set-field "pointCount" %new-12)
                        %old-11)))
      (dex-aput %array-9 %index-10 x2))
    (let* ((%array-13 (java-field "points"))
           (%index-14 (let* ((%old-15 (java-field "pointCount")) (%new-16 (dex-add-int %old-15 1)))
                        (java-set-field "pointCount" %new-16)
                        %old-15)))
      (dex-aput %array-13 %index-14 y2))
    (java-self "point" this x3 y3))
  (:method "rCubicTo" "(FFFFFF)V" (x1 y1 x2 y2 x3 y3) (:public)
    (java-self "cubicTo" this (dex-add-float (java-field "lastX") x1) (dex-add-float (java-field "lastY") y1)
      (dex-add-float (java-field "lastX") x2) (dex-add-float (java-field "lastY") y2)
      (dex-add-float (java-field "lastX") x3) (dex-add-float (java-field "lastY") y3)))
  (:method "close" "()V" () (:public)
    (when (and
            (dex-if-gtz (java-field "verbCount"))
            (dex-if-ne (dex-aget-byte (java-field "verbs") (dex-sub-int (java-field "verbCount") 1))
              (java-sget "CLOSE")))
      (progn (java-self "ensure" this 1 0) (java-self "verb" this (java-sget "CLOSE"))))
    (java-set-field "lastX" (java-field "startX"))
    (java-set-field "lastY" (java-field "startY"))
    (java-set-field "open" 0))
  (:method "arc" "(FFFFFFZ)V" (l t% r b start-angle sweep-angle move-first) (:private)
    (let ((cx (dex-div-float (dex-add-float l r) (dex-int-to-float 2))))
      (let ((cy (dex-div-float (dex-add-float t% b) (dex-int-to-float 2))))
        (let ((rx (dex-div-float (dex-sub-float r l) (dex-int-to-float 2))))
          (let ((ry (dex-div-float (dex-sub-float b t%) (dex-int-to-float 2))))
            (let ((a (dex-invoke-static "~Math;" "toRadians" "(D)D" (dex-float-to-double start-angle))))
              (let ((sx (dex-add-float cx (dex-mul-float rx (dex-double-to-float (dex-invoke-static "~Math;"
                                                                                   "cos" "(D)D" a))))))
                (let ((sy (dex-add-float cy (dex-mul-float ry (dex-double-to-float (dex-invoke-static "~Math;"
                                                                                     "sin" "(D)D" a))))))
                  (if (dex-if-nez move-first) (java-self "moveTo" this sx sy) (java-self "lineTo" this sx sy))
                  (when (dex-if-eqz (dex-cmpl-float sweep-angle (dex-int-to-float 0))) (java-return))
                  (let ((segments (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                                       (dex-sub-double
                                                         (dex-float-to-double (dex-div-float
                                                                                (dex-invoke-static "~Math;"
                                                                                  "abs" "(F)F" sweep-angle)
                                                                                (dex-int-to-float 90)))
                                                         (dex-const-double #x3F1A36E2EB1C432D))))))
                    (let ((step (dex-invoke-static "~Math;" "toRadians" "(D)D"
                                  (dex-float-to-double (dex-div-float sweep-angle (dex-int-to-float segments))))))
                      (let ((k (dex-mul-double
                                 (dex-div-double (dex-const-double #x4010000000000000)
                                   (dex-const-double #x4008000000000000))
                                 (dex-invoke-static "~Math;" "tan" "(D)D"
                                   (dex-div-double step (dex-int-to-double 4))))))
                        (let* ((i 0))
                          (java-loop ((dex-if-lt i segments) (setq i (dex-add-int i 1)))
                            (let ((a0 (dex-add-double a (dex-mul-double (dex-int-to-double i) step))))
                              (let ((a1 (dex-add-double a0 step)))
                                (let ((c0 (dex-double-to-float (dex-invoke-static "~Math;" "cos" "(D)D" a0))))
                                  (let ((s0 (dex-double-to-float (dex-invoke-static "~Math;" "sin" "(D)D" a0))))
                                    (let ((c1 (dex-double-to-float (dex-invoke-static "~Math;" "cos" "(D)D" a1))))
                                      (let ((s1 (dex-double-to-float (dex-invoke-static "~Math;" "sin" "(D)D"
                                                                       a1))))
                                        (java-self "cubicTo" this
                                          (dex-add-float cx (dex-mul-float rx (dex-sub-float c0 (dex-mul-float
                                                                                                  (dex-double-to-float
                                                                                                    k) s0))))
                                          (dex-add-float cy (dex-mul-float ry (dex-add-float s0 (dex-mul-float
                                                                                                  (dex-double-to-float
                                                                                                    k) c0))))
                                          (dex-add-float cx (dex-mul-float rx (dex-add-float c1 (dex-mul-float
                                                                                                  (dex-double-to-float
                                                                                                    k) s1))))
                                          (dex-add-float cy (dex-mul-float ry (dex-sub-float s1 (dex-mul-float
                                                                                                  (dex-double-to-float
                                                                                                    k) c1))))
                                          (dex-add-float cx (dex-mul-float rx c1))
                                          (dex-add-float cy (dex-mul-float ry s1))))))))))))))))))))))
  (:method "arcTo" "(~RectF;FFZ)V" (oval start-angle sweep-angle force-move-to) (:public)
    (dex-invoke-virtual this :self "arcTo" "(FFFFFFZ)V" (dex-iget oval "~RectF;" "left" "F")
      (dex-iget oval "~RectF;" "top" "F") (dex-iget oval "~RectF;" "right" "F")
      (dex-iget oval "~RectF;" "bottom" "F") start-angle sweep-angle force-move-to))
  (:method "arcTo" "(~RectF;FF)V" (oval start-angle sweep-angle) (:public)
    (dex-invoke-virtual this :self "arcTo" "(~RectF;FFZ)V" oval start-angle sweep-angle 0))
  (:method "arcTo" "(FFFFFFZ)V" (left top right bottom start-angle sweep-angle force-move-to) (:public)
    (java-self "arc" this left top right bottom start-angle sweep-angle
      (b2i (or (dex-if-nez force-move-to) (not (dex-if-nez (java-field "open")))))))
  (:method "addArc" "(~RectF;FF)V" (oval start-angle sweep-angle) (:public)
    (dex-invoke-virtual this :self "addArc" "(FFFFFF)V" (dex-iget oval "~RectF;" "left" "F")
      (dex-iget oval "~RectF;" "top" "F") (dex-iget oval "~RectF;" "right" "F")
      (dex-iget oval "~RectF;" "bottom" "F") start-angle sweep-angle))
  (:method "addArc" "(FFFFFF)V" (left top right bottom start-angle sweep-angle) (:public)
    (java-self "arc" this left top right bottom start-angle sweep-angle 1))
  (:method "addRect" "(~RectF;~Path$Direction;)V" (r dir) (:public)
    (dex-invoke-virtual this :self "addRect" "(FFFF~Path$Direction;)V" (dex-iget r "~RectF;" "left" "F")
      (dex-iget r "~RectF;" "top" "F") (dex-iget r "~RectF;" "right" "F") (dex-iget r "~RectF;" "bottom" "F")
      dir))
  (:method "addRect" "(FFFF~Path$Direction;)V" (left top right bottom dir) (:public)
    (java-self "moveTo" this left top)
    (if (dex-if-eq dir (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
      (progn
        (java-self "lineTo" this right top)
        (java-self "lineTo" this right bottom)
        (java-self "lineTo" this left bottom))
      (progn
        (java-self "lineTo" this left bottom)
        (java-self "lineTo" this right bottom)
        (java-self "lineTo" this right top)))
    (java-self "close" this))
  (:method "addOval" "(~RectF;~Path$Direction;)V" (oval dir) (:public)
    (dex-invoke-virtual this :self "addOval" "(FFFF~Path$Direction;)V" (dex-iget oval "~RectF;" "left" "F")
      (dex-iget oval "~RectF;" "top" "F") (dex-iget oval "~RectF;" "right" "F")
      (dex-iget oval "~RectF;" "bottom" "F") dir))
  (:method "addOval" "(FFFF~Path$Direction;)V" (left top right bottom dir) (:public)
    (dex-invoke-virtual this :self "addRoundRect" "(FFFFFF~Path$Direction;)V" left top right bottom
      (dex-div-float (dex-sub-float right left) (dex-int-to-float 2))
      (dex-div-float (dex-sub-float bottom top) (dex-int-to-float 2)) dir))
  (:method "addCircle" "(FFF~Path$Direction;)V" (x y radius dir) (:public)
    (dex-invoke-virtual this :self "addOval" "(FFFF~Path$Direction;)V" (dex-sub-float x radius)
      (dex-sub-float y radius) (dex-add-float x radius) (dex-add-float y radius) dir))
  (:method "addRoundRect" "(~RectF;FF~Path$Direction;)V" (rect rx ry dir) (:public)
    (dex-invoke-virtual this :self "addRoundRect" "(FFFFFF~Path$Direction;)V"
      (dex-iget rect "~RectF;" "left" "F") (dex-iget rect "~RectF;" "top" "F")
      (dex-iget rect "~RectF;" "right" "F") (dex-iget rect "~RectF;" "bottom" "F") rx ry dir))
  (:method "addRoundRect" "(FFFFFF~Path$Direction;)V" (left top right bottom rx ry dir) (:public)
    (dex-invoke-virtual this :self "addRoundRect" "(FFFF[F~Path$Direction;)V" left top right bottom
      (java-array "[F" rx ry rx ry rx ry rx ry) dir))
  (:method "addRoundRect" "(~RectF;[F~Path$Direction;)V" (rect radii dir) (:public)
    (dex-invoke-virtual this :self "addRoundRect" "(FFFF[F~Path$Direction;)V"
      (dex-iget rect "~RectF;" "left" "F") (dex-iget rect "~RectF;" "top" "F")
      (dex-iget rect "~RectF;" "right" "F") (dex-iget rect "~RectF;" "bottom" "F") radii dir))
  (:method "addRoundRect" "(FFFF[F~Path$Direction;)V" (l t% r b radii dir) (:public)
    (when (or (dex-if-gez (dex-cmpl-float l r)) (dex-if-gez (dex-cmpl-float t% b))) (java-return))
    (let ((w (dex-sub-float r l)))
      (let ((h (dex-sub-float b t%)))
        (let ((rad (dex-new-array "[F" 8)))
          (let* ((i 0))
            (java-loop ((dex-if-lt i 8) (setq i (dex-add-int i 1)))
              (let* ((%array-3 rad) (%index-4 i))
                (dex-aput %array-3 %index-4
                  (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0) (dex-aget radii i))))))
          (let ((scale (dex-int-to-float 1)))
            (setq scale (dex-invoke-static "~Math;" "min" "(FF)F" scale
                          (java-static "fit" w (dex-add-float (dex-aget rad 0) (dex-aget rad 2)))))
            (setq scale (dex-invoke-static "~Math;" "min" "(FF)F" scale
                          (java-static "fit" w (dex-add-float (dex-aget rad 4) (dex-aget rad 6)))))
            (setq scale (dex-invoke-static "~Math;" "min" "(FF)F" scale
                          (java-static "fit" h (dex-add-float (dex-aget rad 1) (dex-aget rad 7)))))
            (setq scale (dex-invoke-static "~Math;" "min" "(FF)F" scale
                          (java-static "fit" h (dex-add-float (dex-aget rad 3) (dex-aget rad 5)))))
            (when (dex-if-ltz (dex-cmpg-float scale (dex-int-to-float 1)))
              (let* ((i-2 0))
                (java-loop ((dex-if-lt i-2 8) (setq i-2 (dex-add-int i-2 1)))
                  (let* ((%array-8 rad) (%index-9 i-2))
                    (dex-aput %array-8 %index-9 (dex-mul-float (dex-aget %array-8 %index-9) scale))))))
            (let ((tlx (dex-aget rad 0)))
              (let ((tly (dex-aget rad 1)))
                (let ((trx (dex-aget rad 2)))
                  (let ((try_ (dex-aget rad 3)))
                    (let ((brx (dex-aget rad 4)))
                      (let ((bry (dex-aget rad 5)))
                        (let ((blx (dex-aget rad 6)))
                          (let ((bly (dex-aget rad 7)))
                            (let ((k (java-sget "KAPPA")))
                              (if (dex-if-eq dir (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
                                (progn
                                  (java-self "moveTo" this (dex-add-float l tlx) t%)
                                  (java-self "lineTo" this (dex-sub-float r trx) t%)
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float trx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float try_ (dex-int-to-float 0))))
                                    (java-self "cubicTo" this
                                      (dex-add-float (dex-sub-float r trx) (dex-mul-float k trx)) t% r
                                      (dex-sub-float (dex-add-float t% try_) (dex-mul-float k try_)) r
                                      (dex-add-float t% try_)))
                                  (java-self "lineTo" this r (dex-sub-float b bry))
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float brx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float bry (dex-int-to-float 0))))
                                    (java-self "cubicTo" this r
                                      (dex-add-float (dex-sub-float b bry) (dex-mul-float k bry))
                                      (dex-add-float (dex-sub-float r brx) (dex-mul-float k brx)) b
                                      (dex-sub-float r brx) b))
                                  (java-self "lineTo" this (dex-add-float l blx) b)
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float blx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float bly (dex-int-to-float 0))))
                                    (java-self "cubicTo" this
                                      (dex-sub-float (dex-add-float l blx) (dex-mul-float k blx)) b l
                                      (dex-add-float (dex-sub-float b bly) (dex-mul-float k bly)) l
                                      (dex-sub-float b bly)))
                                  (java-self "lineTo" this l (dex-add-float t% tly))
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float tlx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float tly (dex-int-to-float 0))))
                                    (java-self "cubicTo" this l
                                      (dex-sub-float (dex-add-float t% tly) (dex-mul-float k tly))
                                      (dex-sub-float (dex-add-float l tlx) (dex-mul-float k tlx)) t%
                                      (dex-add-float l tlx) t%)))
                                (progn
                                  (java-self "moveTo" this (dex-add-float l tlx) t%)
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float tlx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float tly (dex-int-to-float 0))))
                                    (java-self "cubicTo" this
                                      (dex-sub-float (dex-add-float l tlx) (dex-mul-float k tlx)) t% l
                                      (dex-sub-float (dex-add-float t% tly) (dex-mul-float k tly)) l
                                      (dex-add-float t% tly)))
                                  (java-self "lineTo" this l (dex-sub-float b bly))
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float blx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float bly (dex-int-to-float 0))))
                                    (java-self "cubicTo" this l
                                      (dex-add-float (dex-sub-float b bly) (dex-mul-float k bly))
                                      (dex-sub-float (dex-add-float l blx) (dex-mul-float k blx)) b
                                      (dex-add-float l blx) b))
                                  (java-self "lineTo" this (dex-sub-float r brx) b)
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float brx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float bry (dex-int-to-float 0))))
                                    (java-self "cubicTo" this
                                      (dex-add-float (dex-sub-float r brx) (dex-mul-float k brx)) b r
                                      (dex-add-float (dex-sub-float b bry) (dex-mul-float k bry)) r
                                      (dex-sub-float b bry)))
                                  (java-self "lineTo" this r (dex-add-float t% try_))
                                  (when (or
                                          (dex-if-gtz (dex-cmpl-float trx (dex-int-to-float 0)))
                                          (dex-if-gtz (dex-cmpl-float try_ (dex-int-to-float 0))))
                                    (java-self "cubicTo" this r
                                      (dex-sub-float (dex-add-float t% try_) (dex-mul-float k try_))
                                      (dex-add-float (dex-sub-float r trx) (dex-mul-float k trx)) t%
                                      (dex-sub-float r trx) t%))))
                              (java-self "close" this)))))))))))))))
  (:method "fit" "(FF)F" (side sum) (:private :static)
    (java-return (if (and
                       (dex-if-gtz (dex-cmpl-float sum side))
                       (dex-if-gtz (dex-cmpl-float sum (dex-int-to-float 0))))
                   (dex-div-float side sum)
                   (dex-int-to-float 1))))
  (:method "addPath" "(~Path;FF)V" (src dx dy) (:public)
    (let ((p (java-new :self "(~Path;)V" src)))
      (dex-invoke-virtual p :self "offset" "(FF)V" dx dy)
      (java-self "append" this p)))
  (:method "addPath" "(~Path;)V" (src) (:public) (java-self "append" this src))
  (:method "addPath" "(~Path;~Matrix;)V" (src matrix) (:public)
    (let ((p (java-new :self "(~Path;)V" src)))
      (dex-invoke-virtual p :self "transform" "(~Matrix;)V" matrix)
      (java-self "append" this p)))
  (:method "append" "(~Path;)V" (src) (:private)
    (java-self "ensure" this (dex-iget src :self "verbCount" "I") (dex-iget src :self "pointCount" "I"))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V"
      (dex-iget-object src :self "verbs" "[B") 0 (java-field "verbs") (java-field "verbCount")
      (dex-iget src :self "verbCount" "I"))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V"
      (dex-iget-object src :self "points" "[F") 0 (java-field "points") (java-field "pointCount")
      (dex-iget src :self "pointCount" "I"))
    (java-set-field "verbCount" (dex-add-int (java-field "verbCount") (dex-iget src :self "verbCount" "I")))
    (java-set-field "pointCount" (dex-add-int (java-field "pointCount") (dex-iget src :self "pointCount" "I")))
    (when (dex-if-ge (dex-iget src :self "pointCount" "I") 2)
      (progn
        (java-set-field "lastX" (dex-aget (java-field "points") (dex-sub-int (java-field "pointCount") 2)))
        (java-set-field "lastY" (dex-aget (java-field "points") (dex-sub-int (java-field "pointCount") 1)))))
    (java-set-field "open" (dex-iget-boolean src :self "open" "Z"))
    (java-set-field "startX" (dex-iget src :self "startX" "F"))
    (java-set-field "startY" (dex-iget src :self "startY" "F"))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "offset" "(FF~Path;)V" (dx dy dst) (:public)
    (when (and (dex-if-nez dst) (dex-if-ne dst this))
      (progn (java-self "set" dst this) (dex-invoke-virtual dst :self "offset" "(FF)V" dx dy) (java-return)))
    (dex-invoke-virtual this :self "offset" "(FF)V" dx dy))
  (:method "offset" "(FF)V" (dx dy) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "pointCount")) (setq i (dex-add-int i 2)))
        (let* ((%array-3 (java-field "points")) (%index-4 i))
          (dex-aput %array-3 %index-4 (dex-add-float (dex-aget %array-3 %index-4) dx)))
        (let* ((%array-5 (java-field "points")) (%index-6 (dex-add-int i 1)))
          (dex-aput %array-5 %index-6 (dex-add-float (dex-aget %array-5 %index-6) dy)))))
    (java-set-field "lastX" (dex-add-float (java-field "lastX") dx))
    (java-set-field "lastY" (dex-add-float (java-field "lastY") dy))
    (java-set-field "startX" (dex-add-float (java-field "startX") dx))
    (java-set-field "startY" (dex-add-float (java-field "startY") dy))
    (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
  (:method "setLastPoint" "(FF)V" (dx dy) (:public)
    (if (dex-if-ge (java-field "pointCount") 2)
      (progn
        (let* ((%array-1 (java-field "points")) (%index-2 (dex-sub-int (java-field "pointCount") 2)))
          (dex-aput %array-1 %index-2 dx))
        (let* ((%array-3 (java-field "points")) (%index-4 (dex-sub-int (java-field "pointCount") 1)))
          (dex-aput %array-3 %index-4 dy))
        (java-set-field "lastX" dx)
        (java-set-field "lastY" dy)
        (java-set-field "generation" (dex-add-int (java-field "generation") 1)))
      (java-self "moveTo" this dx dy)))
  (:method "transform" "(~Matrix;~Path;)V" (matrix dst) (:public)
    (when (and (dex-if-nez dst) (dex-if-ne dst this))
      (progn
        (java-self "set" dst this)
        (dex-invoke-virtual dst :self "transform" "(~Matrix;)V" matrix)
        (java-return)))
    (dex-invoke-virtual this :self "transform" "(~Matrix;)V" matrix))
  (:method "transform" "(~Matrix;)V" (matrix) (:public)
    (dex-invoke-virtual matrix "~Matrix;" "mapPoints" "([FI[FII)V" (java-field "points") 0
      (java-field "points") 0 (dex-div-int (java-field "pointCount") 2))
    (let ((p (java-array "[F" (java-field "lastX") (java-field "lastY") (java-field "startX")
               (java-field "startY"))))
      (dex-invoke-virtual matrix "~Matrix;" "mapPoints" "([F)V" p)
      (java-set-field "lastX" (dex-aget p 0))
      (java-set-field "lastY" (dex-aget p 1))
      (java-set-field "startX" (dex-aget p 2))
      (java-set-field "startY" (dex-aget p 3))
      (java-set-field "generation" (dex-add-int (java-field "generation") 1))))
  (:method "computeBounds" "(~RectF;Z)V" (bounds exact) (:public)
    (when (dex-if-eqz (java-field "pointCount"))
      (progn
        (dex-invoke-virtual bounds "~RectF;" "set" "(FFFF)V" (dex-int-to-float 0) (dex-int-to-float 0)
          (dex-int-to-float 0) (dex-int-to-float 0))
        (java-return)))
    (let ((l (dex-aget (java-field "points") 0)))
      (let ((t% (dex-aget (java-field "points") 1)))
        (let ((r l))
          (let ((b t%))
            (let* ((i 2))
              (java-loop ((dex-if-lt i (java-field "pointCount")) (setq i (dex-add-int i 2)))
                (setq l (dex-invoke-static "~Math;" "min" "(FF)F" l (dex-aget (java-field "points") i)))
                (setq r (dex-invoke-static "~Math;" "max" "(FF)F" r (dex-aget (java-field "points") i)))
                (setq t% (dex-invoke-static "~Math;" "min" "(FF)F" t%
                           (dex-aget (java-field "points") (dex-add-int i 1))))
                (setq b (dex-invoke-static "~Math;" "max" "(FF)F" b
                          (dex-aget (java-field "points") (dex-add-int i 1))))))
            (dex-invoke-virtual bounds "~RectF;" "set" "(FFFF)V" l t% r b))))))
  (:method "op" "(~Path;~Path$Op;)Z" (path op) (:public)
    (java-return (dex-invoke-virtual this :self "op" "(~Path;~Path;~Path$Op;)Z" this path op)))
  (:method "op" "(~Path;~Path;~Path$Op;)Z" (path1 path2 op) (:public)
    (let ((a (java-new :self "(~Path;)V" path1)))
      (let ((b (java-new :self "(~Path;)V" path2)))
        (block break-1
          (let ((%switch-2 (dex-invoke-virtual op "~Path$Op;" "ordinal" "()I")))
            (tagbody
              (dex-sparse-switch %switch-2 ((2) case-3) ((3) case-4) ((0) case-5) ((4) case-6) ((1) case-7)
                (:default case-8))
              case-3
              case-4
              (java-self "set" this a)
              (java-self "append" this b)
              (java-self "setFillType" this
                (if (dex-if-eq op (dex-sget-object "~Path$Op;" "XOR" "~Path$Op;"))
                  (dex-sget-object "~Path$FillType;" "EVEN_ODD" "~Path$FillType;")
                  (dex-sget-object "~Path$FillType;" "WINDING" "~Path$FillType;")))
              (java-return 1)
              case-5
              (java-self "set" this a)
              (java-self "append" this b)
              (java-self "setFillType" this (dex-sget-object "~Path$FillType;" "EVEN_ODD" "~Path$FillType;"))
              (java-return 1)
              case-6
              (java-self "set" this b)
              (java-self "append" this a)
              (java-self "setFillType" this (dex-sget-object "~Path$FillType;" "EVEN_ODD" "~Path$FillType;"))
              (java-return 1)
              case-7
              (let ((ra (java-new "~RectF;" "()V")))
                (let ((rb (java-new "~RectF;" "()V")))
                  (java-self "computeBounds" a ra 1)
                  (java-self "computeBounds" b rb 1)
                  (java-self "set" this a)
                  (when (and
                          (dex-if-le (dex-iget a :self "verbCount" "I") 6)
                          (dex-if-le (dex-iget b :self "verbCount" "I") 6))
                    (progn
                      (java-self "reset" this)
                      (when (dex-if-nez (dex-invoke-virtual ra "~RectF;" "intersect" "(~RectF;)Z" rb))
                        (dex-invoke-virtual this :self "addRect" "(~RectF;~Path$Direction;)V" ra
                          (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;")))))
                  (java-return 1)))
              case-8
              (java-return 0)))))))
  (:method "approximate" "(F)[F" (acceptable-error) (:public)
    (let ((m (java-new "~PathMeasure;" "(~Path;Z)V" this 0)))
      (let ((pts (java-new "~ArrayList;" "()V")))
        (let ((total (dex-int-to-float 0)))
          (block break-1
            (loop
              (block continue-2
                (setq total (dex-add-float total (dex-invoke-virtual m "~PathMeasure;" "getLength" "()F"))))
              (unless (dex-if-nez (dex-invoke-virtual m "~PathMeasure;" "nextContour" "()Z"))
                (return-from break-1))))
          (dex-invoke-virtual m "~PathMeasure;" "setPath" "(~Path;Z)V" this 0)
          (let ((done (dex-int-to-float 0)))
            (block break-3
              (loop
                (block continue-4
                  (let ((len (dex-invoke-virtual m "~PathMeasure;" "getLength" "()F")))
                    (let ((step (dex-invoke-static "~Math;" "max" "(FF)F"
                                  (dex-mul-float acceptable-error (dex-int-to-float 4))
                                  (dex-div-float len (dex-int-to-float 64)))))
                      (let ((pos (dex-new-array "[F" 2)))
                        (let* ((d (dex-int-to-float 0)))
                          (java-loop ((dex-if-lez (dex-cmpg-float d len)) (setq d (dex-add-float d step)))
                            (dex-invoke-virtual m "~PathMeasure;" "getPosTan" "(F[F[F)Z" d pos 0)
                            (dex-invoke-virtual pts "~ArrayList;" "add" "(~Object;)Z"
                              (java-array "[F"
                                (if (dex-if-eqz (dex-cmpl-float total (dex-int-to-float 0)))
                                  (dex-int-to-float 0)
                                  (dex-div-float (dex-add-float done d) total)) (dex-aget pos 0)
                                (dex-aget pos 1)))))
                        (setq done (dex-add-float done len))))))
                (unless (dex-if-nez (dex-invoke-virtual m "~PathMeasure;" "nextContour" "()Z"))
                  (return-from break-3))))
            (let ((out (dex-new-array "[F" (dex-mul-int (dex-invoke-virtual pts "~ArrayList;" "size" "()I") 3))))
              (let* ((i 0))
                (java-loop ((dex-if-lt i (dex-invoke-virtual pts "~ArrayList;" "size" "()I"))
                            (setq i (dex-add-int i 1)))
                  (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V"
                    (dex-check-cast "[F" (dex-invoke-virtual pts "~ArrayList;" "get" "(I)~Object;" i)) 0 out
                    (dex-mul-int i 3) 3)))
              (java-return out)))))))
  (:method "flatten" "(F[Z)~List;" (tolerance closed-out) (:public)
    (let ((contours (java-new "~ArrayList;" "()V")))
      (let ((cur (dex-new-array "[F" 16)))
        (let ((n 0))
          (let ((p 0))
            (let ((contour -1))
              (let ((x (dex-int-to-float 0)))
                (let ((y (dex-int-to-float 0)))
                  (let ((closed (java-new "~ArrayList;" "()V")))
                    (let* ((i 0))
                      (java-loop ((dex-if-lt i (java-field "verbCount")) (setq i (dex-add-int i 1)))
                        (let ((v (dex-aget-byte (java-field "verbs") i)))
                          (if (dex-if-eq v (java-sget "MOVE"))
                            (progn
                              (when (dex-if-gtz n)
                                (progn
                                  (dex-invoke-virtual contours "~ArrayList;" "add" "(~Object;)Z"
                                    (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" cur n))
                                  (dex-invoke-virtual closed "~ArrayList;" "add" "(~Object;)Z"
                                    (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))))
                              (setq n 0)
                              (setq x (dex-aget (java-field "points")
                                        (let* ((%old-3 p) (%new-4 (dex-add-int %old-3 1)))
                                          (setq p %new-4)
                                          %old-3)))
                              (setq y (dex-aget (java-field "points")
                                        (let* ((%old-5 p) (%new-6 (dex-add-int %old-5 1)))
                                          (setq p %new-6)
                                          %old-5)))
                              (when (dex-if-gt (dex-add-int n 2) (dex-array-length cur))
                                (setq cur (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" cur
                                            (dex-mul-int (dex-array-length cur) 2))))
                              (let* ((%array-7 cur)
                                     (%index-8 (let* ((%old-9 n) (%new-10 (dex-add-int %old-9 1)))
                                                 (setq n %new-10)
                                                 %old-9)))
                                (dex-aput %array-7 %index-8 x))
                              (let* ((%array-11 cur)
                                     (%index-12 (let* ((%old-13 n) (%new-14 (dex-add-int %old-13 1)))
                                                  (setq n %new-14)
                                                  %old-13)))
                                (dex-aput %array-11 %index-12 y)))
                            (if (dex-if-eq v (java-sget "LINE"))
                              (progn
                                (setq x (dex-aget (java-field "points")
                                          (let* ((%old-15 p) (%new-16 (dex-add-int %old-15 1)))
                                            (setq p %new-16)
                                            %old-15)))
                                (setq y (dex-aget (java-field "points")
                                          (let* ((%old-17 p) (%new-18 (dex-add-int %old-17 1)))
                                            (setq p %new-18)
                                            %old-17)))
                                (when (dex-if-gt (dex-add-int n 2) (dex-array-length cur))
                                  (setq cur (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" cur
                                              (dex-mul-int (dex-array-length cur) 2))))
                                (let* ((%array-19 cur)
                                       (%index-20 (let* ((%old-21 n) (%new-22 (dex-add-int %old-21 1)))
                                                    (setq n %new-22)
                                                    %old-21)))
                                  (dex-aput %array-19 %index-20 x))
                                (let* ((%array-23 cur)
                                       (%index-24 (let* ((%old-25 n) (%new-26 (dex-add-int %old-25 1)))
                                                    (setq n %new-26)
                                                    %old-25)))
                                  (dex-aput %array-23 %index-24 y)))
                              (if (or (dex-if-eq v (java-sget "QUAD")) (dex-if-eq v (java-sget "CUBIC")))
                                (let ((count (if (dex-if-eq v (java-sget "QUAD")) 2 3)))
                                  (let ((c (dex-new-array "[F" (dex-add-int 2 (dex-mul-int 2 count)))))
                                    (let* ((%array-27 c) (%index-28 0)) (dex-aput %array-27 %index-28 x))
                                    (let* ((%array-29 c) (%index-30 1)) (dex-aput %array-29 %index-30 y))
                                    (let* ((k 0))
                                      (java-loop ((dex-if-lt k (dex-mul-int 2 count))
                                                  (setq k (dex-add-int k 1)))
                                        (let* ((%array-33 c) (%index-34 (dex-add-int 2 k)))
                                          (dex-aput %array-33 %index-34
                                            (dex-aget (java-field "points")
                                              (let* ((%old-35 p) (%new-36 (dex-add-int %old-35 1)))
                                                (setq p %new-36)
                                                %old-35))))))
                                    (let ((len (dex-int-to-float 0)))
                                      (let* ((k-2 0))
                                        (java-loop ((dex-if-lt k-2 count) (setq k-2 (dex-add-int k-2 1)))
                                          (setq len (dex-add-float len (dex-double-to-float (dex-invoke-static
                                                                                              "~Math;" "hypot"
                                                                                              "(DD)D"
                                                                                              (dex-float-to-double (dex-sub-float
                                                                                                                     (dex-aget
                                                                                                                       c (dex-add-int
                                                                                                                           (dex-mul-int
                                                                                                                             2
                                                                                                                             k-2)
                                                                                                                           2)) (dex-aget
                                                                                                                                 c (dex-mul-int
                                                                                                                                     2
                                                                                                                                     k-2))))
                                                                                              (dex-float-to-double (dex-sub-float
                                                                                                                     (dex-aget
                                                                                                                       c (dex-add-int
                                                                                                                           (dex-mul-int
                                                                                                                             2
                                                                                                                             k-2)
                                                                                                                           3)) (dex-aget
                                                                                                                                 c (dex-add-int
                                                                                                                                     (dex-mul-int
                                                                                                                                       2
                                                                                                                                       k-2)
                                                                                                                                     1))))))))))
                                      (let ((steps (dex-invoke-static "~Math;" "max" "(II)I" 1
                                                     (dex-invoke-static "~Math;" "min" "(II)I" 256
                                                       (dex-double-to-int (dex-invoke-static "~Math;" "ceil"
                                                                            "(D)D" (dex-invoke-static "~Math;"
                                                                                     "sqrt" "(D)D" (dex-float-to-double (dex-div-float
                                                                                                                          len (dex-invoke-static
                                                                                                                                "~Math;"
                                                                                                                                "max"
                                                                                                                                "(FF)F"
                                                                                                                                tolerance (dex-const-float
                                                                                                                                            #x3A83126F)))))))))))
                                        (let* ((s 1))
                                          (java-loop ((dex-if-le s steps) (setq s (dex-add-int s 1)))
                                            (let ((t% (dex-div-float (dex-int-to-float s)
                                                        (dex-int-to-float steps))))
                                              (let ((u (dex-sub-float (dex-int-to-float 1) t%)))
                                                (let ((px 0))
                                                  (let ((py 0))
                                                    (if (dex-if-eq v (java-sget "QUAD"))
                                                      (progn
                                                        (setq px (dex-add-float
                                                                   (dex-add-float
                                                                     (dex-mul-float (dex-mul-float u u)
                                                                       (dex-aget c 0)) (dex-mul-float
                                                                                         (dex-mul-float
                                                                                           (dex-mul-float
                                                                                             (dex-int-to-float
                                                                                               2) u) t%) (dex-aget
                                                                                                           c 2)))
                                                                   (dex-mul-float (dex-mul-float t% t%)
                                                                     (dex-aget c 4))))
                                                        (setq py (dex-add-float
                                                                   (dex-add-float
                                                                     (dex-mul-float (dex-mul-float u u)
                                                                       (dex-aget c 1)) (dex-mul-float
                                                                                         (dex-mul-float
                                                                                           (dex-mul-float
                                                                                             (dex-int-to-float
                                                                                               2) u) t%) (dex-aget
                                                                                                           c 3)))
                                                                   (dex-mul-float (dex-mul-float t% t%)
                                                                     (dex-aget c 5)))))
                                                      (progn
                                                        (setq px (dex-add-float
                                                                   (dex-add-float
                                                                     (dex-add-float
                                                                       (dex-mul-float
                                                                         (dex-mul-float (dex-mul-float u u) u)
                                                                         (dex-aget c 0)) (dex-mul-float
                                                                                           (dex-mul-float
                                                                                             (dex-mul-float
                                                                                               (dex-mul-float
                                                                                                 (dex-int-to-float
                                                                                                   3) u) u) t%) (dex-aget
                                                                                                                  c
                                                                                                                  2)))
                                                                     (dex-mul-float
                                                                       (dex-mul-float
                                                                         (dex-mul-float
                                                                           (dex-mul-float (dex-int-to-float 3)
                                                                             u) t%) t%) (dex-aget c 4)))
                                                                   (dex-mul-float
                                                                     (dex-mul-float (dex-mul-float t% t%) t%)
                                                                     (dex-aget c 6))))
                                                        (setq py (dex-add-float
                                                                   (dex-add-float
                                                                     (dex-add-float
                                                                       (dex-mul-float
                                                                         (dex-mul-float (dex-mul-float u u) u)
                                                                         (dex-aget c 1)) (dex-mul-float
                                                                                           (dex-mul-float
                                                                                             (dex-mul-float
                                                                                               (dex-mul-float
                                                                                                 (dex-int-to-float
                                                                                                   3) u) u) t%) (dex-aget
                                                                                                                  c
                                                                                                                  3)))
                                                                     (dex-mul-float
                                                                       (dex-mul-float
                                                                         (dex-mul-float
                                                                           (dex-mul-float (dex-int-to-float 3)
                                                                             u) t%) t%) (dex-aget c 5)))
                                                                   (dex-mul-float
                                                                     (dex-mul-float (dex-mul-float t% t%) t%)
                                                                     (dex-aget c 7))))))
                                                    (when (dex-if-gt (dex-add-int n 2) (dex-array-length cur))
                                                      (setq cur (dex-invoke-static "~Arrays;" "copyOf"
                                                                  "([FI)[F" cur (dex-mul-int
                                                                                  (dex-array-length cur) 2))))
                                                    (let* ((%array-43 cur)
                                                           (%index-44 (let* ((%old-45 n)
                                                                             (%new-46 (dex-add-int %old-45 1)))
                                                                        (setq n %new-46)
                                                                        %old-45)))
                                                      (dex-aput %array-43 %index-44 px))
                                                    (let* ((%array-47 cur)
                                                           (%index-48 (let* ((%old-49 n)
                                                                             (%new-50 (dex-add-int %old-49 1)))
                                                                        (setq n %new-50)
                                                                        %old-49)))
                                                      (dex-aput %array-47 %index-48 py))))))))
                                        (setq x (dex-aget c (dex-sub-int (dex-array-length c) 2)))
                                        (setq y (dex-aget c (dex-sub-int (dex-array-length c) 1)))))))
                                (when (dex-if-eq v (java-sget "CLOSE"))
                                  (progn
                                    (when (dex-if-gtz n)
                                      (progn
                                        (dex-invoke-virtual contours "~ArrayList;" "add" "(~Object;)Z"
                                          (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" cur n))
                                        (dex-invoke-virtual closed "~ArrayList;" "add" "(~Object;)Z"
                                          (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 1))
                                        (setq x (dex-aget cur 0))
                                        (setq y (dex-aget cur 1))))
                                    (setq n 0)))))))))
                    (when (dex-if-gtz n)
                      (progn
                        (dex-invoke-virtual contours "~ArrayList;" "add" "(~Object;)Z"
                          (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" cur n))
                        (dex-invoke-virtual closed "~ArrayList;" "add" "(~Object;)Z"
                          (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))))
                    (when (dex-if-nez closed-out)
                      (let* ((i-2 0))
                        (java-loop ((and
                                      (dex-if-lt i-2 (dex-invoke-virtual closed "~ArrayList;" "size" "()I"))
                                      (dex-if-lt i-2 (dex-array-length closed-out)))
                                    (setq i-2 (dex-add-int i-2 1)))
                          (let* ((%array-55 closed-out) (%index-56 i-2))
                            (dex-aput-boolean %array-55 %index-56
                              (dex-invoke-virtual
                                (dex-check-cast "~Boolean;"
                                  (dex-invoke-virtual closed "~ArrayList;" "get" "(I)~Object;" i-2))
                                "~Boolean;" "booleanValue" "()Z"))))))
                    (java-return contours))))))))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Path{" ("I" (java-field "verbCount")) " verbs}"))))
(java-class "~Path$Direction;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Path;")
  (:enums "CW" "CCW")
  (:field "$VALUES" "[~Path$Direction;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "CW" :self (java-new :self "(~String;I)V" (dex-const-string "CW") 0))
    (dex-sput-object :self "CCW" :self (java-new :self "(~String;I)V" (dex-const-string "CCW") 1))
    (let ((%values (dex-new-array "[~Path$Direction;" 2)))
      (dex-aput-object %values 0 (dex-sget-object :self "CW" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "CCW" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Path$FillType;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Path;")
  (:enums "WINDING" "EVEN_ODD" "INVERSE_WINDING" "INVERSE_EVEN_ODD")
  (:field "$VALUES" "[~Path$FillType;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "WINDING" :self (java-new :self "(~String;I)V" (dex-const-string "WINDING") 0))
    (dex-sput-object :self "EVEN_ODD" :self (java-new :self "(~String;I)V" (dex-const-string "EVEN_ODD") 1))
    (dex-sput-object :self "INVERSE_WINDING"
      :self (java-new :self "(~String;I)V" (dex-const-string "INVERSE_WINDING") 2))
    (dex-sput-object :self "INVERSE_EVEN_ODD"
      :self (java-new :self "(~String;I)V" (dex-const-string "INVERSE_EVEN_ODD") 3))
    (let ((%values (dex-new-array "[~Path$FillType;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "WINDING" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "EVEN_ODD" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "INVERSE_WINDING" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "INVERSE_EVEN_ODD" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Path$Op;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Path;")
  (:enums "DIFFERENCE" "INTERSECT" "UNION" "XOR" "REVERSE_DIFFERENCE")
  (:field "$VALUES" "[~Path$Op;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "DIFFERENCE"
      :self (java-new :self "(~String;I)V" (dex-const-string "DIFFERENCE") 0))
    (dex-sput-object :self "INTERSECT" :self (java-new :self "(~String;I)V" (dex-const-string "INTERSECT") 1))
    (dex-sput-object :self "UNION" :self (java-new :self "(~String;I)V" (dex-const-string "UNION") 2))
    (dex-sput-object :self "XOR" :self (java-new :self "(~String;I)V" (dex-const-string "XOR") 3))
    (dex-sput-object :self "REVERSE_DIFFERENCE"
      :self (java-new :self "(~String;I)V" (dex-const-string "REVERSE_DIFFERENCE") 4))
    (let ((%values (dex-new-array "[~Path$Op;" 5)))
      (dex-aput-object %values 0 (dex-sget-object :self "DIFFERENCE" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "INTERSECT" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "UNION" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "XOR" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "REVERSE_DIFFERENCE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~PathEffect;"
  (:super "~Object;" :access (:public) :source t)
  (:field "intervals" "[F")
  (:field "phase" "F")
  (:super-init "()V" ()))
(java-class "~PathMeasure;"
  (:super "~Object;" :access (:public) :source t)
  (:field "contours" "~List;" (:private))
  (:field "closed" "[Z" (:private))
  (:field "index" "I" (:private))
  (:field "forceClosed" "Z" (:private))
  (:field "lengths" "[F" (:private))
  (:consts ("POSITION_MATRIX_FLAG" 1) ("TANGENT_MATRIX_FLAG" 2))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "contours" (dex-invoke-static "~Collections;" "emptyList" "()~List;"))
    (java-set-field "closed" (dex-new-array "[Z" 0))
    (java-set-field "lengths" (dex-new-array "[F" 0)))
  (:method "<init>" "(~Path;Z)V" (path force-closed) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "contours" (dex-invoke-static "~Collections;" "emptyList" "()~List;"))
    (java-set-field "closed" (dex-new-array "[Z" 0))
    (java-set-field "lengths" (dex-new-array "[F" 0))
    (java-self "setPath" this path force-closed))
  (:method "setPath" "(~Path;Z)V" (path force-closed) (:public)
    (java-set-field "forceClosed" force-closed)
    (java-set-field "index" 0)
    (when (dex-if-eqz path)
      (progn
        (java-set-field "contours" (dex-invoke-static "~Collections;" "emptyList" "()~List;"))
        (java-return)))
    (java-set-field "closed" (dex-new-array "[Z" (dex-add-int
                                                   (dex-invoke-virtual path "~Path;" "verbCount" "()I") 1)))
    (java-set-field "contours"
      (dex-invoke-virtual path "~Path;" "flatten" "(F[Z)~List;" (dex-const-float #x3E800000)
        (java-field "closed")))
    (java-set-field "lengths"
      (dex-new-array "[F" (dex-invoke-interface (java-field "contours") "~List;" "size" "()I")))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length (java-field "lengths"))) (setq i (dex-add-int i 1)))
        (let* ((%array-3 (java-field "lengths")) (%index-4 i))
          (dex-aput %array-3 %index-4 (java-self "length" this i))))))
  (:method "isClosed" "(I)Z" (i) (:private)
    (java-return (b2i (or
                        (dex-if-nez (java-field "forceClosed"))
                        (dex-if-nez (dex-aget-boolean (java-field "closed") i))))))
  (:method "length" "(I)F" (i) (:private)
    (let ((c (dex-check-cast "[F" (dex-invoke-interface (java-field "contours") "~List;" "get" "(I)~Object;" i))))
      (let ((len (dex-int-to-float 0)))
        (let* ((k 2))
          (java-loop ((dex-if-lt k (dex-array-length c)) (setq k (dex-add-int k 2)))
            (setq len (dex-add-float len (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                                                (dex-float-to-double (dex-sub-float
                                                                                       (dex-aget c k) (dex-aget
                                                                                                        c (dex-sub-int
                                                                                                            k
                                                                                                            2))))
                                                                (dex-float-to-double (dex-sub-float
                                                                                       (dex-aget c (dex-add-int
                                                                                                     k 1)) (dex-aget
                                                                                                             c (dex-sub-int
                                                                                                                 k
                                                                                                                 1))))))))))
        (when (and
                (dex-if-nez (dex-invoke-direct this :self "isClosed" "(I)Z" i))
                (dex-if-ge (dex-array-length c) 4))
          (setq len (dex-add-float len (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                                              (dex-float-to-double (dex-sub-float
                                                                                     (dex-aget c 0) (dex-aget
                                                                                                      c (dex-sub-int
                                                                                                          (dex-array-length
                                                                                                            c)
                                                                                                          2))))
                                                              (dex-float-to-double (dex-sub-float
                                                                                     (dex-aget c 1) (dex-aget
                                                                                                      c (dex-sub-int
                                                                                                          (dex-array-length
                                                                                                            c)
                                                                                                          1)))))))))
        (java-return len))))
  (:method "getLength" "()F" () (:public)
    (java-return (if (dex-if-lt (java-field "index") (dex-array-length (java-field "lengths")))
                   (dex-aget (java-field "lengths") (java-field "index"))
                   (dex-int-to-float 0))))
  (:method "isClosed" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-lt (java-field "index")
                          (dex-invoke-interface (java-field "contours") "~List;" "size" "()I"))
                        (dex-if-nez (dex-invoke-direct this :self "isClosed" "(I)Z" (java-field "index")))))))
  (:method "nextContour" "()Z" () (:public)
    (java-return (b2i (dex-if-lt
                        (let* ((%old-1 (java-field "index")) (%new-2 (dex-add-int %old-1 1)))
                          (java-set-field "index" %new-2)
                          %new-2) (dex-invoke-interface (java-field "contours") "~List;" "size" "()I")))))
  (:method "points" "()[F" () (:private)
    (let ((c (dex-check-cast "[F" (dex-invoke-interface (java-field "contours") "~List;" "get" "(I)~Object;"
                                    (java-field "index")))))
      (when (or
              (not (dex-if-nez (dex-invoke-direct this :self "isClosed" "(I)Z" (java-field "index"))))
              (dex-if-lt (dex-array-length c) 4))
        (java-return c))
      (let ((p (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" c (dex-add-int (dex-array-length c) 2))))
        (let* ((%array-1 p) (%index-2 (dex-array-length c))) (dex-aput %array-1 %index-2 (dex-aget c 0)))
        (let* ((%array-3 p) (%index-4 (dex-add-int (dex-array-length c) 1)))
          (dex-aput %array-3 %index-4 (dex-aget c 1)))
        (java-return p))))
  (:method "getPosTan" "(F[F[F)Z" (distance pos tan) (:public)
    (when (dex-if-ge (java-field "index") (dex-invoke-interface (java-field "contours") "~List;" "size" "()I"))
      (java-return 0))
    (let ((p (java-self "points" this)))
      (when (dex-if-lt (dex-array-length p) 4)
        (progn
          (when (and (dex-if-nez pos) (dex-if-ge (dex-array-length p) 2))
            (progn
              (let* ((%array-1 pos) (%index-2 0)) (dex-aput %array-1 %index-2 (dex-aget p 0)))
              (let* ((%array-3 pos) (%index-4 1)) (dex-aput %array-3 %index-4 (dex-aget p 1)))))
          (java-return (b2i (dex-if-ge (dex-array-length p) 2)))))
      (setq distance (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                       (dex-invoke-static "~Math;" "min" "(FF)F" distance (java-self "getLength" this))))
      (let* ((k 2))
        (java-loop ((dex-if-lt k (dex-array-length p)) (setq k (dex-add-int k 2)))
          (let ((dx (dex-sub-float (dex-aget p k) (dex-aget p (dex-sub-int k 2)))))
            (let ((dy (dex-sub-float (dex-aget p (dex-add-int k 1)) (dex-aget p (dex-sub-int k 1)))))
              (let ((seg (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                                (dex-float-to-double dx) (dex-float-to-double dy)))))
                (when (or
                        (dex-if-lez (dex-cmpg-float distance seg))
                        (dex-if-eq k (dex-sub-int (dex-array-length p) 2)))
                  (let ((t% (if (dex-if-eqz (dex-cmpl-float seg (dex-int-to-float 0)))
                              (dex-int-to-float 0)
                              (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 1)
                                (dex-div-float distance seg)))))
                    (when (dex-if-nez pos)
                      (progn
                        (let* ((%array-7 pos) (%index-8 0))
                          (dex-aput %array-7 %index-8
                            (dex-add-float (dex-aget p (dex-sub-int k 2)) (dex-mul-float dx t%))))
                        (let* ((%array-9 pos) (%index-10 1))
                          (dex-aput %array-9 %index-10
                            (dex-add-float (dex-aget p (dex-sub-int k 1)) (dex-mul-float dy t%))))))
                    (when (dex-if-nez tan)
                      (progn
                        (let* ((%array-11 tan) (%index-12 0))
                          (dex-aput %array-11 %index-12
                            (if (dex-if-eqz (dex-cmpl-float seg (dex-int-to-float 0)))
                              (dex-int-to-float 1)
                              (dex-div-float dx seg))))
                        (let* ((%array-13 tan) (%index-14 1))
                          (dex-aput %array-13 %index-14
                            (if (dex-if-eqz (dex-cmpl-float seg (dex-int-to-float 0)))
                              (dex-int-to-float 0)
                              (dex-div-float dy seg))))))
                    (java-return 1)))
                (setq distance (dex-sub-float distance seg)))))))
      (java-return 0)))
  (:method "getMatrix" "(F~Matrix;I)Z" (distance matrix flags) (:public)
    (let ((pos (dex-new-array "[F" 2)))
      (let ((tan (dex-new-array "[F" 2)))
        (when (not (dex-if-nez (java-self "getPosTan" this distance pos tan))) (java-return 0))
        (dex-invoke-virtual matrix "~Matrix;" "reset" "()V")
        (when (dex-if-nez (dex-and-int flags 2))
          (dex-invoke-virtual matrix "~Matrix;" "setSinCos" "(FFFF)V" (dex-aget tan 1) (dex-aget tan 0)
            (dex-int-to-float 0) (dex-int-to-float 0)))
        (when (dex-if-nez (dex-and-int flags 1))
          (dex-invoke-virtual matrix "~Matrix;" "postTranslate" "(FF)Z" (dex-aget pos 0) (dex-aget pos 1)))
        (java-return 1))))
  (:method "getSegment" "(FF~Path;Z)Z" (start-d stop-d dst start-with-move-to) (:public)
    (when (dex-if-ge (java-field "index") (dex-invoke-interface (java-field "contours") "~List;" "size" "()I"))
      (java-return 0))
    (let ((len (java-self "getLength" this)))
      (setq start-d (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0) start-d))
      (setq stop-d (dex-invoke-static "~Math;" "min" "(FF)F" len stop-d))
      (when (dex-if-gez (dex-cmpl-float start-d stop-d)) (java-return 0))
      (let ((p (java-self "points" this)))
        (let ((pos (dex-new-array "[F" 2)))
          (java-self "getPosTan" this start-d pos 0)
          (if (dex-if-nez start-with-move-to)
            (dex-invoke-virtual dst "~Path;" "moveTo" "(FF)V" (dex-aget pos 0) (dex-aget pos 1))
            (dex-invoke-virtual dst "~Path;" "lineTo" "(FF)V" (dex-aget pos 0) (dex-aget pos 1)))
          (let ((d (dex-int-to-float 0)))
            (let* ((k 2))
              (java-loop ((dex-if-lt k (dex-array-length p)) (setq k (dex-add-int k 2)))
                (setq d (dex-add-float d (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                                                (dex-float-to-double (dex-sub-float
                                                                                       (dex-aget p k) (dex-aget
                                                                                                        p (dex-sub-int
                                                                                                            k
                                                                                                            2))))
                                                                (dex-float-to-double (dex-sub-float
                                                                                       (dex-aget p (dex-add-int
                                                                                                     k 1)) (dex-aget
                                                                                                             p (dex-sub-int
                                                                                                                 k
                                                                                                                 1))))))))
                (when (and (dex-if-gtz (dex-cmpl-float d start-d)) (dex-if-ltz (dex-cmpg-float d stop-d)))
                  (dex-invoke-virtual dst "~Path;" "lineTo" "(FF)V" (dex-aget p k)
                    (dex-aget p (dex-add-int k 1))))
                (when (dex-if-gez (dex-cmpl-float d stop-d)) (return-from break))))
            (java-self "getPosTan" this stop-d pos 0)
            (dex-invoke-virtual dst "~Path;" "lineTo" "(FF)V" (dex-aget pos 0) (dex-aget pos 1))
            (java-return 1)))))))
(java-class "~Picture;"
  (:super "~Object;" :access (:public) :source t)
  (:field "list" "~DisplayList;" (:private))
  (:fields "I" (:private) "width" "height")
  (:field "recording" "~Canvas;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "list" (java-new "~DisplayList;" "()V")))
  (:method "<init>" "(~Picture;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "list" (java-new "~DisplayList;" "()V"))
    (java-set-field "list" (dex-iget-object src :self "list" "~DisplayList;"))
    (java-set-field "width" (dex-iget src :self "width" "I"))
    (java-set-field "height" (dex-iget src :self "height" "I")))
  (:method "beginRecording" "(II)~Canvas;" (width height) (:public)
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "list" (java-new "~DisplayList;" "()V"))
    (java-set-field "recording" (java-new "~Canvas;" "(~DisplayList;II)V" (java-field "list") width height))
    (java-return (java-field "recording")))
  (:method "endRecording" "()V" () (:public)
    (when (dex-if-nez (java-field "recording"))
      (dex-invoke-virtual (java-field "list") "~DisplayList;" "finish" "()V"))
    (java-set-field "recording" 0))
  (:get "getWidth" "width")
  (:get "getHeight" "height")
  (:method "requiresHardwareAcceleration" "()Z" () (:public) (java-return 0))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawPicture" "(~Picture;)V" this))
  (:get "list" "list" ()))
(java-class "~PixelFormat;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("UNKNOWN" 0) ("TRANSLUCENT" -3) ("TRANSPARENT" -2) ("OPAQUE" -1) ("RGBA_8888" 1) ("RGBX_8888" 2)
    ("RGB_888" 3) ("RGB_565" 4) ("RGBA_F16" 22) ("RGBA_1010102" 43))
  (:fields "I" (:public) "bytesPerPixel" "bitsPerPixel")
  (:super-init "()V" ())
  (:method "formatHasAlpha" "(I)Z" (format) (:public :static)
    (java-return (b2i (or
                        (or
                          (or
                            (or
                              (dex-if-eq format (java-sget "TRANSLUCENT"))
                              (dex-if-eq format (java-sget "TRANSPARENT")))
                            (dex-if-eq format (java-sget "RGBA_8888")))
                          (dex-if-eq format (java-sget "RGBA_F16")))
                        (dex-if-eq format (java-sget "RGBA_1010102")))))))
(java-class "~Point;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:fields "I" (:public) "x" "y")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" ())
  (:method "<init>" "(II)V" (x y) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" x)
    (java-set-field "y" y))
  (:method "<init>" "(~Point;)V" (p) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" (dex-iget p :self "x" "I"))
    (java-set-field "y" (dex-iget p :self "y" "I")))
  (:method "set" "(II)V" (x y) (:public) (java-set-field "x" x) (java-set-field "y" y))
  (:method "negate" "()V" () (:public :final)
    (java-set-field "x" (dex-neg-int (java-field "x")))
    (java-set-field "y" (dex-neg-int (java-field "y"))))
  (:method "offset" "(II)V" (dx dy) (:public :final)
    (java-set-field "x" (dex-add-int (java-field "x") dx))
    (java-set-field "y" (dex-add-int (java-field "y") dy)))
  (:method "equals" "(II)Z" (x y) (:public :final)
    (java-return (b2i (and (dex-if-eq (java-field "x") x) (dex-if-eq (java-field "y") y)))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((p 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance p :self o)
                              (dex-if-eq (dex-iget p :self "x" "I") (java-field "x")))
                            (dex-if-eq (dex-iget p :self "y" "I") (java-field "y"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int (dex-mul-int (java-field "x") 31) (java-field "y"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Point(" ("I" (java-field "x")) ", " ("I" (java-field "y")) ")")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "x"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "y")))
  (:method "readFromParcel" "(~Parcel;)V" (in) (:public)
    (java-set-field "x" (dex-invoke-virtual in "~Parcel;" "readInt" "()I"))
    (java-set-field "y" (dex-invoke-virtual in "~Parcel;" "readInt" "()I")))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "CREATOR" (java-new "~Point$1;" "()V"))))
(java-class "~Point$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~Point;" (in) (:public)
    (let ((p (java-new "~Point;" "()V")))
      (dex-invoke-virtual p "~Point;" "readFromParcel" "(~Parcel;)V" in)
      (java-return p)))
  (:method "newArray" "(I)[~Point;" (size) (:public) (java-return (dex-new-array "[~Point;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~Point;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~Point;"))
(java-class "~PointF;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:fields "F" (:public) "x" "y")
  (:super-init "()V" ())
  (:method "<init>" "(FF)V" (x y) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" x)
    (java-set-field "y" y))
  (:method "<init>" "(~Point;)V" (p) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" (dex-int-to-float (dex-iget p "~Point;" "x" "I")))
    (java-set-field "y" (dex-int-to-float (dex-iget p "~Point;" "y" "I"))))
  (:method "<init>" "(~PointF;)V" (p) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "x" (dex-iget p :self "x" "F"))
    (java-set-field "y" (dex-iget p :self "y" "F")))
  (:method "set" "(FF)V" (x y) (:public :final) (java-set-field "x" x) (java-set-field "y" y))
  (:method "set" "(~PointF;)V" (p) (:public :final)
    (java-set-field "x" (dex-iget p :self "x" "F"))
    (java-set-field "y" (dex-iget p :self "y" "F")))
  (:method "negate" "()V" () (:public :final)
    (java-set-field "x" (dex-neg-float (java-field "x")))
    (java-set-field "y" (dex-neg-float (java-field "y"))))
  (:method "offset" "(FF)V" (dx dy) (:public :final)
    (java-set-field "x" (dex-add-float (java-field "x") dx))
    (java-set-field "y" (dex-add-float (java-field "y") dy)))
  (:method "equals" "(FF)Z" (x y) (:public :final)
    (java-return (b2i (and
                        (dex-if-eqz (dex-cmpl-float (java-field "x") x))
                        (dex-if-eqz (dex-cmpl-float (java-field "y") y))))))
  (:method "length" "()F" () (:public :final)
    (java-return (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                        (dex-float-to-double (java-field "x"))
                                        (dex-float-to-double (java-field "y"))))))
  (:method "length" "(FF)F" (x y) (:public :static)
    (java-return (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D" (dex-float-to-double x)
                                        (dex-float-to-double y)))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((p 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance p :self o)
                              (dex-if-eqz (dex-cmpl-float (dex-iget p :self "x" "F") (java-field "x"))))
                            (dex-if-eqz (dex-cmpl-float (dex-iget p :self "y" "F") (java-field "y")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "x")) 31)
                   (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "y")))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "PointF(" ("F" (java-field "x")) ", " ("F" (java-field "y")) ")")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeFloat" "(F)V" (java-field "x"))
    (dex-invoke-virtual out "~Parcel;" "writeFloat" "(F)V" (java-field "y"))))
(java-class "~PorterDuff;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "modeToInt" "(~PorterDuff$Mode;)I" (mode) (:public :static)
    (java-return (dex-iget mode "~PorterDuff$Mode;" "nativeInt" "I")))
  (:method "intToMode" "(I)~PorterDuff$Mode;" (val) (:public :static)
    (java-for-each (m "[~PorterDuff$Mode;" (dex-invoke-static "~PorterDuff$Mode;" "values"
                                             "()[~PorterDuff$Mode;"))
      (when (dex-if-eq (dex-iget m "~PorterDuff$Mode;" "nativeInt" "I") val) (java-return m)))
    (java-return (dex-sget-object "~PorterDuff$Mode;" "CLEAR" "~PorterDuff$Mode;"))))
(java-class "~PorterDuff$Mode;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~PorterDuff;")
  (:enums "CLEAR" "SRC" "DST" "SRC_OVER" "DST_OVER" "SRC_IN" "DST_IN" "SRC_OUT" "DST_OUT" "SRC_ATOP"
    "DST_ATOP" "XOR" "DARKEN" "LIGHTEN" "MULTIPLY" "SCREEN" "ADD" "OVERLAY")
  (:field "nativeInt" "I" (:public :final))
  (:field "$VALUES" "[~PorterDuff$Mode;" (:private :static :final :synthetic))
  (:method "<init>" "(~String;II)V" (%name %ordinal native-int) (:private :constructor)
    (dex-invoke-direct this "~Enum;" "<init>" "(~String;I)V" %name %ordinal)
    (java-set-field "nativeInt" native-int))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "CLEAR" :self (java-new :self "(~String;II)V" (dex-const-string "CLEAR") 0 0))
    (dex-sput-object :self "SRC" :self (java-new :self "(~String;II)V" (dex-const-string "SRC") 1 1))
    (dex-sput-object :self "DST" :self (java-new :self "(~String;II)V" (dex-const-string "DST") 2 2))
    (dex-sput-object :self "SRC_OVER" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_OVER") 3 3))
    (dex-sput-object :self "DST_OVER" :self (java-new :self "(~String;II)V" (dex-const-string "DST_OVER") 4 4))
    (dex-sput-object :self "SRC_IN" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_IN") 5 5))
    (dex-sput-object :self "DST_IN" :self (java-new :self "(~String;II)V" (dex-const-string "DST_IN") 6 6))
    (dex-sput-object :self "SRC_OUT" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_OUT") 7 7))
    (dex-sput-object :self "DST_OUT" :self (java-new :self "(~String;II)V" (dex-const-string "DST_OUT") 8 8))
    (dex-sput-object :self "SRC_ATOP" :self (java-new :self "(~String;II)V" (dex-const-string "SRC_ATOP") 9 9))
    (dex-sput-object :self "DST_ATOP"
      :self (java-new :self "(~String;II)V" (dex-const-string "DST_ATOP") 10 10))
    (dex-sput-object :self "XOR" :self (java-new :self "(~String;II)V" (dex-const-string "XOR") 11 11))
    (dex-sput-object :self "DARKEN" :self (java-new :self "(~String;II)V" (dex-const-string "DARKEN") 12 16))
    (dex-sput-object :self "LIGHTEN" :self (java-new :self "(~String;II)V" (dex-const-string "LIGHTEN") 13 17))
    (dex-sput-object :self "MULTIPLY"
      :self (java-new :self "(~String;II)V" (dex-const-string "MULTIPLY") 14 13))
    (dex-sput-object :self "SCREEN" :self (java-new :self "(~String;II)V" (dex-const-string "SCREEN") 15 14))
    (dex-sput-object :self "ADD" :self (java-new :self "(~String;II)V" (dex-const-string "ADD") 16 12))
    (dex-sput-object :self "OVERLAY" :self (java-new :self "(~String;II)V" (dex-const-string "OVERLAY") 17 15))
    (let ((%values (dex-new-array "[~PorterDuff$Mode;" 18)))
      (dex-aput-object %values 0 (dex-sget-object :self "CLEAR" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "SRC" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "DST" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "SRC_OVER" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "DST_OVER" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "SRC_IN" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "DST_IN" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "SRC_OUT" :self))
      (dex-aput-object %values 8 (dex-sget-object :self "DST_OUT" :self))
      (dex-aput-object %values 9 (dex-sget-object :self "SRC_ATOP" :self))
      (dex-aput-object %values 10 (dex-sget-object :self "DST_ATOP" :self))
      (dex-aput-object %values 11 (dex-sget-object :self "XOR" :self))
      (dex-aput-object %values 12 (dex-sget-object :self "DARKEN" :self))
      (dex-aput-object %values 13 (dex-sget-object :self "LIGHTEN" :self))
      (dex-aput-object %values 14 (dex-sget-object :self "MULTIPLY" :self))
      (dex-aput-object %values 15 (dex-sget-object :self "SCREEN" :self))
      (dex-aput-object %values 16 (dex-sget-object :self "ADD" :self))
      (dex-aput-object %values 17 (dex-sget-object :self "OVERLAY" :self))
      (java-sput "$VALUES" %values))))
(java-class "~PorterDuffColorFilter;"
  (:super "~ColorFilter;" :access (:public) :source t)
  (:field "pdMode" "~PorterDuff$Mode;" (:private :final))
  (:method "<init>" "(I~PorterDuff$Mode;)V" (color mode) (:public :constructor)
    (dex-invoke-direct this "~ColorFilter;" "<init>" "()V")
    (dex-iput this "~ColorFilter;" "kind" "I" 1)
    (dex-iput this "~ColorFilter;" "color" "I" color)
    (java-set-field "pdMode" mode)
    (dex-iput-object this "~ColorFilter;" "mode" "~BlendMode;"
      (dex-invoke-static "~BlendMode;" "fromPorterDuff" "(~PorterDuff$Mode;)~BlendMode;" mode)))
  (:method "getColor" "()I" () (:public) (java-return (dex-iget this "~ColorFilter;" "color" "I")))
  (:get "getMode" "pdMode")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((f 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance f :self o)
                              (dex-if-eq (dex-iget f "~ColorFilter;" "color" "I")
                                (dex-iget this "~ColorFilter;" "color" "I")))
                            (dex-if-eq (dex-iget-object f :self "pdMode" "~PorterDuff$Mode;")
                              (java-field "pdMode"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int 31 (dex-invoke-virtual (java-field "pdMode") "~PorterDuff$Mode;" "hashCode"
                                     "()I")) (dex-iget this "~ColorFilter;" "color" "I")))))
(java-class "Landroid/graphics/PorterDuffXfermode;"
  (:super "~Xfermode;" :access (:public) :source t)
  (:method "<init>" "(~PorterDuff$Mode;)V" (mode) (:public :constructor)
    (dex-invoke-direct this "~Xfermode;" "<init>" "()V")
    (dex-iput-object this "~Xfermode;" "mode" "~BlendMode;"
      (dex-invoke-static "~BlendMode;" "fromPorterDuff" "(~PorterDuff$Mode;)~BlendMode;" mode))))
(java-class "~RadialGradient;"
  (:super "~Shader;" :access (:public) :source t)
  (:method "<init>" "(FFF[I[F~Shader$TileMode;)V" (center-x center-y radius colors stops tile)
      (:public :constructor)
    (dex-invoke-direct this "~Shader;" "<init>" "()V")
    (dex-iput this "~Shader;" "kind" "I" 2)
    (dex-iput-object this "~Shader;" "points" "[F" (java-array "[F" center-x center-y radius))
    (dex-iput-object this "~Shader;" "colors" "[I"
      (dex-check-cast "[I" (dex-invoke-virtual colors "[I" "clone" "()~Object;")))
    (dex-iput-object this "~Shader;" "positions" "[F"
      (if (dex-if-nez stops) (dex-check-cast "[F" (dex-invoke-virtual stops "[F" "clone" "()~Object;")) 0))
    (dex-iput-object this "~Shader;" "tile" "~Shader$TileMode;" tile))
  (:method "<init>" "(FFF[J[F~Shader$TileMode;)V" (center-x center-y radius colors stops tile)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFF[I[F~Shader$TileMode;)V" center-x center-y radius
      (dex-invoke-static "~Shader;" "argb" "([J)[I" colors) stops tile))
  (:method "<init>" "(FFFII~Shader$TileMode;)V" (center-x center-y radius center-color edge-color tile)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFF[I[F~Shader$TileMode;)V" center-x center-y radius
      (java-array "[I" center-color edge-color) 0 tile))
  (:method "<init>" "(FFFJJ~Shader$TileMode;)V" (center-x center-y radius center-color edge-color tile)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FFF[I[F~Shader$TileMode;)V" center-x center-y radius
      (java-array "[I" (dex-invoke-static "~Color;" "toArgb" "(J)I" center-color)
        (dex-invoke-static "~Color;" "toArgb" "(J)I" edge-color)) 0 tile)))
(java-class "~RecordingCanvas;"
  (:super "~Canvas;" :access (:public) :source t)
  (:field "node" "~RenderNode;" (:final))
  (:method "<init>" "(~RenderNode;~DisplayList;II)V" (node list width height) (:constructor)
    (dex-invoke-direct this "~Canvas;" "<init>" "(~DisplayList;II)V" list width height)
    (java-set-field "node" node))
  (:method "restart" "(~DisplayList;II)V" (list width height) ()
    (dex-iput-object this "~Canvas;" "list" "~DisplayList;" list)
    (dex-iput-object this "~Canvas;" "w" "~DisplayList$Writer;"
      (dex-invoke-virtual list "~DisplayList;" "writer" "()~DisplayList$Writer;"))
    (dex-invoke-virtual this :self "begin" "(II)V" width height)))
(java-class "~Rect;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:fields "I" (:public) "left" "top" "right" "bottom")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" ())
  (:method "<init>" "(IIII)V" (left top right bottom) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (dex-invoke-virtual this :self "set" "(IIII)V" left top right bottom))
  (:method "<init>" "(~Rect;)V" (r) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-nez r) (dex-invoke-virtual this :self "set" "(~Rect;)V" r)))
  (:method "<init>" "(~RectF;)V" (r) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (dex-invoke-virtual this :self "set" "(IIII)V" (dex-float-to-int (dex-iget r "~RectF;" "left" "F"))
      (dex-float-to-int (dex-iget r "~RectF;" "top" "F"))
      (dex-float-to-int (dex-iget r "~RectF;" "right" "F"))
      (dex-float-to-int (dex-iget r "~RectF;" "bottom" "F"))))
  (:method "set" "(IIII)V" (left top right bottom) (:public)
    (java-set-field "left" left)
    (java-set-field "top" top)
    (java-set-field "right" right)
    (java-set-field "bottom" bottom))
  (:method "set" "(~Rect;)V" (r) (:public)
    (dex-invoke-virtual this :self "set" "(IIII)V" (dex-iget r :self "left" "I") (dex-iget r :self "top" "I")
      (dex-iget r :self "right" "I") (dex-iget r :self "bottom" "I")))
  (:method "setEmpty" "()V" () (:public)
    (java-set-field "left" (let ((%value-3 (let ((%value-2 (let ((%value-1 0))
                                                             (java-set-field "bottom" %value-1)
                                                             %value-1)))
                                             (java-set-field "right" %value-2)
                                             %value-2)))
                             (java-set-field "top" %value-3)
                             %value-3)))
  (:method "isEmpty" "()Z" () (:public)
    (java-return (b2i (or
                        (dex-if-ge (java-field "left") (java-field "right"))
                        (dex-if-ge (java-field "top") (java-field "bottom"))))))
  (:method "width" "()I" () (:public) (java-return (dex-sub-int (java-field "right") (java-field "left"))))
  (:method "height" "()I" () (:public) (java-return (dex-sub-int (java-field "bottom") (java-field "top"))))
  (:method "centerX" "()I" () (:public)
    (java-return (dex-shr-int (dex-add-int (java-field "left") (java-field "right")) 1)))
  (:method "centerY" "()I" () (:public)
    (java-return (dex-shr-int (dex-add-int (java-field "top") (java-field "bottom")) 1)))
  (:method "exactCenterX" "()F" () (:public)
    (java-return (dex-mul-float (dex-int-to-float (dex-add-int (java-field "left") (java-field "right")))
                   (dex-const-float #x3F000000))))
  (:method "exactCenterY" "()F" () (:public)
    (java-return (dex-mul-float (dex-int-to-float (dex-add-int (java-field "top") (java-field "bottom")))
                   (dex-const-float #x3F000000))))
  (:method "offset" "(II)V" (dx dy) (:public)
    (java-set-field "left" (dex-add-int (java-field "left") dx))
    (java-set-field "top" (dex-add-int (java-field "top") dy))
    (java-set-field "right" (dex-add-int (java-field "right") dx))
    (java-set-field "bottom" (dex-add-int (java-field "bottom") dy)))
  (:method "offsetTo" "(II)V" (x y) (:public)
    (java-set-field "right" (dex-add-int (java-field "right") (dex-sub-int x (java-field "left"))))
    (java-set-field "bottom" (dex-add-int (java-field "bottom") (dex-sub-int y (java-field "top"))))
    (java-set-field "left" x)
    (java-set-field "top" y))
  (:method "inset" "(II)V" (dx dy) (:public)
    (java-set-field "left" (dex-add-int (java-field "left") dx))
    (java-set-field "top" (dex-add-int (java-field "top") dy))
    (java-set-field "right" (dex-sub-int (java-field "right") dx))
    (java-set-field "bottom" (dex-sub-int (java-field "bottom") dy)))
  (:method "inset" "(IIII)V" (l t% r b) (:public)
    (java-set-field "left" (dex-add-int (java-field "left") l))
    (java-set-field "top" (dex-add-int (java-field "top") t%))
    (java-set-field "right" (dex-sub-int (java-field "right") r))
    (java-set-field "bottom" (dex-sub-int (java-field "bottom") b)))
  (:method "inset" "(~Insets;)V" (i) (:public)
    (dex-invoke-virtual this :self "inset" "(IIII)V" (dex-iget i "~Insets;" "left" "I")
      (dex-iget i "~Insets;" "top" "I") (dex-iget i "~Insets;" "right" "I")
      (dex-iget i "~Insets;" "bottom" "I")))
  (:method "contains" "(II)Z" (x y) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (dex-if-lt (java-field "left") (java-field "right"))
                                (dex-if-lt (java-field "top") (java-field "bottom")))
                              (dex-if-ge x (java-field "left")))
                            (dex-if-lt x (java-field "right")))
                          (dex-if-ge y (java-field "top")))
                        (dex-if-lt y (java-field "bottom"))))))
  (:method "contains" "(IIII)Z" (l t% r b) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (dex-if-lt (java-field "left") (java-field "right"))
                                (dex-if-lt (java-field "top") (java-field "bottom")))
                              (dex-if-le (java-field "left") l))
                            (dex-if-le (java-field "top") t%))
                          (dex-if-ge (java-field "right") r))
                        (dex-if-ge (java-field "bottom") b)))))
  (:method "contains" "(~Rect;)Z" (r) (:public)
    (java-return (dex-invoke-virtual this :self "contains" "(IIII)Z" (dex-iget r :self "left" "I")
                   (dex-iget r :self "top" "I") (dex-iget r :self "right" "I") (dex-iget r :self "bottom" "I"))))
  (:method "intersect" "(IIII)Z" (l t% r b) (:public)
    (when (and
            (and
              (and (dex-if-lt (java-field "left") r) (dex-if-lt l (java-field "right")))
              (dex-if-lt (java-field "top") b))
            (dex-if-lt t% (java-field "bottom")))
      (progn
        (java-set-field "left" (dex-invoke-static "~Math;" "max" "(II)I" (java-field "left") l))
        (java-set-field "top" (dex-invoke-static "~Math;" "max" "(II)I" (java-field "top") t%))
        (java-set-field "right" (dex-invoke-static "~Math;" "min" "(II)I" (java-field "right") r))
        (java-set-field "bottom" (dex-invoke-static "~Math;" "min" "(II)I" (java-field "bottom") b))
        (java-return 1)))
    (java-return 0))
  (:method "intersect" "(~Rect;)Z" (r) (:public)
    (java-return (dex-invoke-virtual this :self "intersect" "(IIII)Z" (dex-iget r :self "left" "I")
                   (dex-iget r :self "top" "I") (dex-iget r :self "right" "I") (dex-iget r :self "bottom" "I"))))
  (:method "setIntersect" "(~Rect;~Rect;)Z" (a b) (:public)
    (when (and
            (and
              (and
                (dex-if-lt (dex-iget a :self "left" "I") (dex-iget b :self "right" "I"))
                (dex-if-lt (dex-iget b :self "left" "I") (dex-iget a :self "right" "I")))
              (dex-if-lt (dex-iget a :self "top" "I") (dex-iget b :self "bottom" "I")))
            (dex-if-lt (dex-iget b :self "top" "I") (dex-iget a :self "bottom" "I")))
      (progn
        (dex-invoke-virtual this :self "set" "(IIII)V"
          (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget a :self "left" "I")
            (dex-iget b :self "left" "I"))
          (dex-invoke-static "~Math;" "max" "(II)I" (dex-iget a :self "top" "I") (dex-iget b :self "top" "I"))
          (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget a :self "right" "I")
            (dex-iget b :self "right" "I"))
          (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget a :self "bottom" "I")
            (dex-iget b :self "bottom" "I")))
        (java-return 1)))
    (java-return 0))
  (:method "intersects" "(IIII)Z" (l t% r b) (:public)
    (java-return (b2i (and
                        (and
                          (and (dex-if-lt (java-field "left") r) (dex-if-lt l (java-field "right")))
                          (dex-if-lt (java-field "top") b))
                        (dex-if-lt t% (java-field "bottom"))))))
  (:method "intersects" "(~Rect;~Rect;)Z" (a b) (:public :static)
    (java-return (b2i (and
                        (and
                          (and
                            (dex-if-lt (dex-iget a :self "left" "I") (dex-iget b :self "right" "I"))
                            (dex-if-lt (dex-iget b :self "left" "I") (dex-iget a :self "right" "I")))
                          (dex-if-lt (dex-iget a :self "top" "I") (dex-iget b :self "bottom" "I")))
                        (dex-if-lt (dex-iget b :self "top" "I") (dex-iget a :self "bottom" "I"))))))
  (:method "union" "(IIII)V" (l t% r b) (:public)
    (when (or (dex-if-ge l r) (dex-if-ge t% b)) (java-return))
    (if (and
          (dex-if-lt (java-field "left") (java-field "right"))
          (dex-if-lt (java-field "top") (java-field "bottom")))
      (progn
        (java-set-field "left" (dex-invoke-static "~Math;" "min" "(II)I" (java-field "left") l))
        (java-set-field "top" (dex-invoke-static "~Math;" "min" "(II)I" (java-field "top") t%))
        (java-set-field "right" (dex-invoke-static "~Math;" "max" "(II)I" (java-field "right") r))
        (java-set-field "bottom" (dex-invoke-static "~Math;" "max" "(II)I" (java-field "bottom") b)))
      (dex-invoke-virtual this :self "set" "(IIII)V" l t% r b)))
  (:method "union" "(~Rect;)V" (r) (:public)
    (dex-invoke-virtual this :self "union" "(IIII)V" (dex-iget r :self "left" "I")
      (dex-iget r :self "top" "I") (dex-iget r :self "right" "I") (dex-iget r :self "bottom" "I")))
  (:method "union" "(II)V" (x y) (:public)
    (if (dex-if-lt x (java-field "left"))
      (java-set-field "left" x)
      (when (dex-if-gt x (java-field "right")) (java-set-field "right" x)))
    (if (dex-if-lt y (java-field "top"))
      (java-set-field "top" y)
      (when (dex-if-gt y (java-field "bottom")) (java-set-field "bottom" y))))
  (:method "sort" "()V" () (:public)
    (when (dex-if-gt (java-field "left") (java-field "right"))
      (let ((t% (java-field "left")))
        (java-set-field "left" (java-field "right"))
        (java-set-field "right" t%)))
    (when (dex-if-gt (java-field "top") (java-field "bottom"))
      (let ((t%-2 (java-field "top")))
        (java-set-field "top" (java-field "bottom"))
        (java-set-field "bottom" t%-2))))
  (:method "scale" "(F)V" (s) (:public)
    (when (dex-if-nez (dex-cmpl-float s (dex-int-to-float 1)))
      (progn
        (java-set-field "left" (dex-float-to-int (dex-add-float
                                                   (dex-mul-float (dex-int-to-float (java-field "left")) s)
                                                   (dex-const-float #x3F000000))))
        (java-set-field "top" (dex-float-to-int (dex-add-float
                                                  (dex-mul-float (dex-int-to-float (java-field "top")) s)
                                                  (dex-const-float #x3F000000))))
        (java-set-field "right" (dex-float-to-int (dex-add-float
                                                    (dex-mul-float (dex-int-to-float (java-field "right")) s)
                                                    (dex-const-float #x3F000000))))
        (java-set-field "bottom" (dex-float-to-int (dex-add-float
                                                     (dex-mul-float (dex-int-to-float (java-field "bottom")) s)
                                                     (dex-const-float #x3F000000)))))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (java-instance r :self o)
                                  (dex-if-eq (dex-iget r :self "left" "I") (java-field "left")))
                                (dex-if-eq (dex-iget r :self "top" "I") (java-field "top")))
                              (dex-if-eq (dex-iget r :self "right" "I") (java-field "right")))
                            (dex-if-eq (dex-iget r :self "bottom" "I") (java-field "bottom"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int
                     (dex-add-int
                       (dex-mul-int (dex-add-int (dex-mul-int (java-field "left") 31) (java-field "top")) 31)
                       (java-field "right")) 31) (java-field "bottom"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Rect(" ("I" (java-field "left")) ", " ("I" (java-field "top")) " - "
                   ("I" (java-field "right")) ", " ("I" (java-field "bottom")) ")")))
  (:method "toShortString" "()~String;" () (:public)
    (java-return (java-string "[" ("I" (java-field "left")) "," ("I" (java-field "top")) "]["
                   ("I" (java-field "right")) "," ("I" (java-field "bottom")) "]")))
  (:method "flattenToString" "()~String;" () (:public)
    (java-return (java-string ("I" (java-field "left")) " " ("I" (java-field "top")) " "
                   ("I" (java-field "right")) " " ("I" (java-field "bottom")))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "left"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "top"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "right"))
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "bottom")))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "CREATOR" (java-new "~Rect$1;" "()V"))))
(java-class "~Rect$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~Rect;" (in) (:public)
    (java-return (java-new "~Rect;" "(IIII)V" (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I"))))
  (:method "newArray" "(I)[~Rect;" (size) (:public) (java-return (dex-new-array "[~Rect;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~Rect;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~Rect;"))
(java-class "~RectF;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:fields "F" (:public) "left" "top" "right" "bottom")
  (:super-init "()V" ())
  (:method "<init>" "(FFFF)V" (left top right bottom) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (dex-invoke-virtual this :self "set" "(FFFF)V" left top right bottom))
  (:method "<init>" "(~RectF;)V" (r) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-nez r) (dex-invoke-virtual this :self "set" "(~RectF;)V" r)))
  (:method "<init>" "(~Rect;)V" (r) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-nez r) (dex-invoke-virtual this :self "set" "(~Rect;)V" r)))
  (:method "isEmpty" "()Z" () (:public :final)
    (java-return (b2i (not (and
                             (dex-if-ltz (dex-cmpg-float (java-field "left") (java-field "right")))
                             (dex-if-ltz (dex-cmpg-float (java-field "top") (java-field "bottom"))))))))
  (:method "width" "()F" () (:public :final)
    (java-return (dex-sub-float (java-field "right") (java-field "left"))))
  (:method "height" "()F" () (:public :final)
    (java-return (dex-sub-float (java-field "bottom") (java-field "top"))))
  (:method "centerX" "()F" () (:public :final)
    (java-return (dex-mul-float (dex-add-float (java-field "left") (java-field "right"))
                   (dex-const-float #x3F000000))))
  (:method "centerY" "()F" () (:public :final)
    (java-return (dex-mul-float (dex-add-float (java-field "top") (java-field "bottom"))
                   (dex-const-float #x3F000000))))
  (:method "setEmpty" "()V" () (:public)
    (java-set-field "left" (let ((%value-3 (let ((%value-2 (let ((%value-1 (dex-int-to-float 0)))
                                                             (java-set-field "bottom" %value-1)
                                                             %value-1)))
                                             (java-set-field "right" %value-2)
                                             %value-2)))
                             (java-set-field "top" %value-3)
                             %value-3)))
  (:method "set" "(FFFF)V" (left top right bottom) (:public)
    (java-set-field "left" left)
    (java-set-field "top" top)
    (java-set-field "right" right)
    (java-set-field "bottom" bottom))
  (:method "set" "(~RectF;)V" (r) (:public)
    (dex-invoke-virtual this :self "set" "(FFFF)V" (dex-iget r :self "left" "F") (dex-iget r :self "top" "F")
      (dex-iget r :self "right" "F") (dex-iget r :self "bottom" "F")))
  (:method "set" "(~Rect;)V" (r) (:public)
    (dex-invoke-virtual this :self "set" "(FFFF)V" (dex-int-to-float (dex-iget r "~Rect;" "left" "I"))
      (dex-int-to-float (dex-iget r "~Rect;" "top" "I")) (dex-int-to-float (dex-iget r "~Rect;" "right" "I"))
      (dex-int-to-float (dex-iget r "~Rect;" "bottom" "I"))))
  (:method "offset" "(FF)V" (dx dy) (:public)
    (java-set-field "left" (dex-add-float (java-field "left") dx))
    (java-set-field "top" (dex-add-float (java-field "top") dy))
    (java-set-field "right" (dex-add-float (java-field "right") dx))
    (java-set-field "bottom" (dex-add-float (java-field "bottom") dy)))
  (:method "offsetTo" "(FF)V" (x y) (:public)
    (java-set-field "right" (dex-add-float (java-field "right") (dex-sub-float x (java-field "left"))))
    (java-set-field "bottom" (dex-add-float (java-field "bottom") (dex-sub-float y (java-field "top"))))
    (java-set-field "left" x)
    (java-set-field "top" y))
  (:method "inset" "(FF)V" (dx dy) (:public)
    (java-set-field "left" (dex-add-float (java-field "left") dx))
    (java-set-field "top" (dex-add-float (java-field "top") dy))
    (java-set-field "right" (dex-sub-float (java-field "right") dx))
    (java-set-field "bottom" (dex-sub-float (java-field "bottom") dy)))
  (:method "contains" "(FF)Z" (x y) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (dex-if-ltz (dex-cmpg-float (java-field "left") (java-field "right")))
                                (dex-if-ltz (dex-cmpg-float (java-field "top") (java-field "bottom"))))
                              (dex-if-gez (dex-cmpl-float x (java-field "left"))))
                            (dex-if-ltz (dex-cmpg-float x (java-field "right"))))
                          (dex-if-gez (dex-cmpl-float y (java-field "top"))))
                        (dex-if-ltz (dex-cmpg-float y (java-field "bottom")))))))
  (:method "contains" "(FFFF)Z" (l t% r b) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (dex-if-ltz (dex-cmpg-float (java-field "left") (java-field "right")))
                                (dex-if-ltz (dex-cmpg-float (java-field "top") (java-field "bottom"))))
                              (dex-if-lez (dex-cmpg-float (java-field "left") l)))
                            (dex-if-lez (dex-cmpg-float (java-field "top") t%)))
                          (dex-if-gez (dex-cmpl-float (java-field "right") r)))
                        (dex-if-gez (dex-cmpl-float (java-field "bottom") b))))))
  (:method "contains" "(~RectF;)Z" (r) (:public)
    (java-return (dex-invoke-virtual this :self "contains" "(FFFF)Z" (dex-iget r :self "left" "F")
                   (dex-iget r :self "top" "F") (dex-iget r :self "right" "F") (dex-iget r :self "bottom" "F"))))
  (:method "intersect" "(FFFF)Z" (l t% r b) (:public)
    (when (and
            (and
              (and
                (dex-if-ltz (dex-cmpg-float (java-field "left") r))
                (dex-if-ltz (dex-cmpg-float l (java-field "right"))))
              (dex-if-ltz (dex-cmpg-float (java-field "top") b)))
            (dex-if-ltz (dex-cmpg-float t% (java-field "bottom"))))
      (progn
        (java-set-field "left" (dex-invoke-static "~Math;" "max" "(FF)F" (java-field "left") l))
        (java-set-field "top" (dex-invoke-static "~Math;" "max" "(FF)F" (java-field "top") t%))
        (java-set-field "right" (dex-invoke-static "~Math;" "min" "(FF)F" (java-field "right") r))
        (java-set-field "bottom" (dex-invoke-static "~Math;" "min" "(FF)F" (java-field "bottom") b))
        (java-return 1)))
    (java-return 0))
  (:method "intersect" "(~RectF;)Z" (r) (:public)
    (java-return (dex-invoke-virtual this :self "intersect" "(FFFF)Z" (dex-iget r :self "left" "F")
                   (dex-iget r :self "top" "F") (dex-iget r :self "right" "F") (dex-iget r :self "bottom" "F"))))
  (:method "setIntersect" "(~RectF;~RectF;)Z" (a b) (:public)
    (when (and
            (and
              (and
                (dex-if-ltz (dex-cmpg-float (dex-iget a :self "left" "F") (dex-iget b :self "right" "F")))
                (dex-if-ltz (dex-cmpg-float (dex-iget b :self "left" "F") (dex-iget a :self "right" "F"))))
              (dex-if-ltz (dex-cmpg-float (dex-iget a :self "top" "F") (dex-iget b :self "bottom" "F"))))
            (dex-if-ltz (dex-cmpg-float (dex-iget b :self "top" "F") (dex-iget a :self "bottom" "F"))))
      (progn
        (dex-invoke-virtual this :self "set" "(FFFF)V"
          (dex-invoke-static "~Math;" "max" "(FF)F" (dex-iget a :self "left" "F")
            (dex-iget b :self "left" "F"))
          (dex-invoke-static "~Math;" "max" "(FF)F" (dex-iget a :self "top" "F") (dex-iget b :self "top" "F"))
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-iget a :self "right" "F")
            (dex-iget b :self "right" "F"))
          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-iget a :self "bottom" "F")
            (dex-iget b :self "bottom" "F")))
        (java-return 1)))
    (java-return 0))
  (:method "intersects" "(FFFF)Z" (l t% r b) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (dex-if-ltz (dex-cmpg-float (java-field "left") r))
                            (dex-if-ltz (dex-cmpg-float l (java-field "right"))))
                          (dex-if-ltz (dex-cmpg-float (java-field "top") b)))
                        (dex-if-ltz (dex-cmpg-float t% (java-field "bottom")))))))
  (:method "intersects" "(~RectF;~RectF;)Z" (a b) (:public :static)
    (java-return (b2i (and
                        (and
                          (and
                            (dex-if-ltz (dex-cmpg-float (dex-iget a :self "left" "F")
                                          (dex-iget b :self "right" "F")))
                            (dex-if-ltz (dex-cmpg-float (dex-iget b :self "left" "F")
                                          (dex-iget a :self "right" "F"))))
                          (dex-if-ltz (dex-cmpg-float (dex-iget a :self "top" "F")
                                        (dex-iget b :self "bottom" "F"))))
                        (dex-if-ltz (dex-cmpg-float (dex-iget b :self "top" "F")
                                      (dex-iget a :self "bottom" "F")))))))
  (:method "round" "(~Rect;)V" (dst) (:public)
    (dex-invoke-virtual dst "~Rect;" "set" "(IIII)V"
      (dex-invoke-static "~Math;" "round" "(F)I" (java-field "left"))
      (dex-invoke-static "~Math;" "round" "(F)I" (java-field "top"))
      (dex-invoke-static "~Math;" "round" "(F)I" (java-field "right"))
      (dex-invoke-static "~Math;" "round" "(F)I" (java-field "bottom"))))
  (:method "roundOut" "(~Rect;)V" (dst) (:public)
    (dex-invoke-virtual dst "~Rect;" "set" "(IIII)V"
      (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D" (dex-float-to-double (java-field "left"))))
      (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D" (dex-float-to-double (java-field "top"))))
      (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D" (dex-float-to-double (java-field "right"))))
      (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D" (dex-float-to-double (java-field "bottom"))))))
  (:method "union" "(FFFF)V" (l t% r b) (:public)
    (when (or (dex-if-gez (dex-cmpl-float l r)) (dex-if-gez (dex-cmpl-float t% b))) (java-return))
    (if (and
          (dex-if-ltz (dex-cmpg-float (java-field "left") (java-field "right")))
          (dex-if-ltz (dex-cmpg-float (java-field "top") (java-field "bottom"))))
      (progn
        (java-set-field "left" (dex-invoke-static "~Math;" "min" "(FF)F" (java-field "left") l))
        (java-set-field "top" (dex-invoke-static "~Math;" "min" "(FF)F" (java-field "top") t%))
        (java-set-field "right" (dex-invoke-static "~Math;" "max" "(FF)F" (java-field "right") r))
        (java-set-field "bottom" (dex-invoke-static "~Math;" "max" "(FF)F" (java-field "bottom") b)))
      (dex-invoke-virtual this :self "set" "(FFFF)V" l t% r b)))
  (:method "union" "(~RectF;)V" (r) (:public)
    (dex-invoke-virtual this :self "union" "(FFFF)V" (dex-iget r :self "left" "F")
      (dex-iget r :self "top" "F") (dex-iget r :self "right" "F") (dex-iget r :self "bottom" "F")))
  (:method "union" "(FF)V" (x y) (:public)
    (if (dex-if-ltz (dex-cmpg-float x (java-field "left")))
      (java-set-field "left" x)
      (when (dex-if-gtz (dex-cmpl-float x (java-field "right"))) (java-set-field "right" x)))
    (if (dex-if-ltz (dex-cmpg-float y (java-field "top")))
      (java-set-field "top" y)
      (when (dex-if-gtz (dex-cmpl-float y (java-field "bottom"))) (java-set-field "bottom" y))))
  (:method "sort" "()V" () (:public)
    (when (dex-if-gtz (dex-cmpl-float (java-field "left") (java-field "right")))
      (let ((t% (java-field "left")))
        (java-set-field "left" (java-field "right"))
        (java-set-field "right" t%)))
    (when (dex-if-gtz (dex-cmpl-float (java-field "top") (java-field "bottom")))
      (let ((t%-2 (java-field "top")))
        (java-set-field "top" (java-field "bottom"))
        (java-set-field "bottom" t%-2))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (java-instance r :self o)
                                  (dex-if-eqz (dex-cmpl-float (dex-iget r :self "left" "F")
                                                (java-field "left"))))
                                (dex-if-eqz (dex-cmpl-float (dex-iget r :self "top" "F") (java-field "top"))))
                              (dex-if-eqz (dex-cmpl-float (dex-iget r :self "right" "F") (java-field "right"))))
                            (dex-if-eqz (dex-cmpl-float (dex-iget r :self "bottom" "F") (java-field "bottom")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-add-int
                     (dex-add-int
                       (dex-mul-int (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "left"))
                         31) (dex-mul-int
                               (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "top")) 17))
                     (dex-mul-int (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "right")) 7))
                   (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "bottom")))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "RectF(" ("F" (java-field "left")) ", " ("F" (java-field "top")) ", "
                   ("F" (java-field "right")) ", " ("F" (java-field "bottom")) ")")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeFloat" "(F)V" (java-field "left"))
    (dex-invoke-virtual out "~Parcel;" "writeFloat" "(F)V" (java-field "top"))
    (dex-invoke-virtual out "~Parcel;" "writeFloat" "(F)V" (java-field "right"))
    (dex-invoke-virtual out "~Parcel;" "writeFloat" "(F)V" (java-field "bottom"))))
(java-class "~Region;"
  (:super "~Object;" :access (:public) :source t)
  (:field "bounds" "~Rect;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bounds" (java-new "~Rect;" "()V")))
  (:method "<init>" "(~Region;)V" (region) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bounds" (java-new "~Rect;" "()V"))
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(~Rect;)V"
      (dex-iget-object region :self "bounds" "~Rect;")))
  (:method "<init>" "(~Rect;)V" (r) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bounds" (java-new "~Rect;" "()V"))
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(~Rect;)V" r))
  (:method "<init>" "(IIII)V" (left top right bottom) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bounds" (java-new "~Rect;" "()V"))
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(IIII)V" left top right bottom))
  (:delegate "setEmpty" "()V" () "bounds")
  (:method "set" "(~Region;)Z" (region) (:public)
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(~Rect;)V"
      (dex-iget-object region :self "bounds" "~Rect;"))
    (java-return (b2i (not (dex-if-nez (java-self "isEmpty" this))))))
  (:method "set" "(~Rect;)Z" (r) (:public)
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(~Rect;)V" r)
    (java-return (b2i (not (dex-if-nez (java-self "isEmpty" this))))))
  (:method "set" "(IIII)Z" (left top right bottom) (:public)
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(IIII)V" left top right bottom)
    (java-return (b2i (not (dex-if-nez (java-self "isEmpty" this))))))
  (:method "setPath" "(~Path;~Region;)Z" (path clip) (:public)
    (let ((b (java-new "~RectF;" "()V")))
      (dex-invoke-virtual path "~Path;" "computeBounds" "(~RectF;Z)V" b 1)
      (let ((r (java-new "~Rect;" "()V")))
        (dex-invoke-virtual b "~RectF;" "roundOut" "(~Rect;)V" r)
        (when (not (dex-if-nez (dex-invoke-virtual r "~Rect;" "intersect" "(~Rect;)Z"
                                 (dex-iget-object clip :self "bounds" "~Rect;"))))
          (dex-invoke-virtual r "~Rect;" "setEmpty" "()V"))
        (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(~Rect;)V" r)
        (java-return (b2i (not (dex-if-nez (java-self "isEmpty" this))))))))
  (:delegate "isEmpty" "()Z" () "bounds")
  (:method "isRect" "()Z" () (:public) (java-return 1))
  (:method "isComplex" "()Z" () (:public) (java-return 0))
  (:method "getBounds" "()~Rect;" () (:public)
    (java-return (java-new "~Rect;" "(~Rect;)V" (java-field "bounds"))))
  (:method "getBounds" "(~Rect;)Z" (r) (:public)
    (dex-invoke-virtual r "~Rect;" "set" "(~Rect;)V" (java-field "bounds"))
    (java-return (b2i (not (dex-if-nez (java-self "isEmpty" this))))))
  (:delegate "contains" "(II)Z" (x y) "bounds")
  (:method "quickContains" "(~Rect;)Z" (r) (:public)
    (java-return (dex-invoke-virtual (java-field "bounds") "~Rect;" "contains" "(~Rect;)Z" r)))
  (:method "quickContains" "(IIII)Z" (left top right bottom) (:public)
    (java-return (dex-invoke-virtual (java-field "bounds") "~Rect;" "contains" "(IIII)Z" left top right bottom)))
  (:method "quickReject" "(~Rect;)Z" (r) (:public)
    (java-return (b2i (not (dex-if-nez (dex-invoke-static "~Rect;" "intersects" "(~Rect;~Rect;)Z"
                                         (java-field "bounds") r))))))
  (:method "quickReject" "(IIII)Z" (left top right bottom) (:public)
    (java-return (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "bounds") "~Rect;" "intersects"
                                         "(IIII)Z" left top right bottom))))))
  (:method "translate" "(II)V" (dx dy) (:public)
    (dex-invoke-virtual (java-field "bounds") "~Rect;" "offset" "(II)V" dx dy))
  (:method "union" "(~Rect;)Z" (r) (:public :final)
    (java-return (dex-invoke-virtual this :self "op" "(~Rect;~Region$Op;)Z" r
                   (dex-sget-object "~Region$Op;" "UNION" "~Region$Op;"))))
  (:method "op" "(~Rect;~Region$Op;)Z" (r op) (:public)
    (java-return (dex-invoke-virtual this :self "op" "(~Rect;~Rect;~Region$Op;)Z" (java-field "bounds") r op)))
  (:method "op" "(IIII~Region$Op;)Z" (left top right bottom op) (:public)
    (java-return (dex-invoke-virtual this :self "op" "(~Rect;~Region$Op;)Z"
                   (java-new "~Rect;" "(IIII)V" left top right bottom) op)))
  (:method "op" "(~Region;~Region$Op;)Z" (region op) (:public)
    (java-return (dex-invoke-virtual this :self "op" "(~Rect;~Region$Op;)Z"
                   (dex-iget-object region :self "bounds" "~Rect;") op)))
  (:method "op" "(~Rect;~Rect;~Region$Op;)Z" (a b op) (:public)
    (let ((r (java-new "~Rect;" "(~Rect;)V" a)))
      (block break-1
        (let ((%switch-2 (dex-invoke-virtual op "~Region$Op;" "ordinal" "()I")))
          (tagbody
            (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) ((3) case-5) ((5) case-6) ((4) case-7)
              (:default case-8))
            case-3
            (when (not (dex-if-nez (dex-invoke-virtual r "~Rect;" "intersect" "(~Rect;)Z" b)))
              (dex-invoke-virtual r "~Rect;" "setEmpty" "()V"))
            (return-from break-1)
            case-4
            case-5
            (dex-invoke-virtual r "~Rect;" "union" "(~Rect;)V" b)
            (return-from break-1)
            case-6
            (dex-invoke-virtual r "~Rect;" "set" "(~Rect;)V" b)
            (return-from break-1)
            case-7
            (dex-invoke-virtual r "~Rect;" "set" "(~Rect;)V" b)
            (return-from break-1)
            case-8
            (return-from break-1))))
      (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(~Rect;)V" r)
      (java-return (b2i (not (dex-if-nez (java-self "isEmpty" this)))))))
  (:method "op" "(~Rect;~Region;~Region$Op;)Z" (rect region op) (:public)
    (java-return (dex-invoke-virtual this :self "op" "(~Rect;~Rect;~Region$Op;)Z" rect
                   (dex-iget-object region :self "bounds" "~Rect;") op)))
  (:method "op" "(~Region;~Region;~Region$Op;)Z" (a b op) (:public)
    (java-return (dex-invoke-virtual this :self "op" "(~Rect;~Rect;~Region$Op;)Z"
                   (dex-iget-object a :self "bounds" "~Rect;") (dex-iget-object b :self "bounds" "~Rect;") op)))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (java-instance r :self o)
                            (dex-if-nez (dex-invoke-virtual (dex-iget-object r :self "bounds" "~Rect;")
                                          "~Rect;" "equals" "(~Object;)Z" (java-field "bounds")))))))))
  (:delegate "hashCode" "()I" () "bounds")
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Region" ("~String;" (dex-invoke-virtual (java-field "bounds") "~Rect;"
                                                     "toShortString" "()~String;"))))))
(java-class "~Region$Op;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Region;")
  (:enums "DIFFERENCE" "INTERSECT" "UNION" "XOR" "REVERSE_DIFFERENCE" "REPLACE")
  (:field "$VALUES" "[~Region$Op;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "DIFFERENCE"
      :self (java-new :self "(~String;I)V" (dex-const-string "DIFFERENCE") 0))
    (dex-sput-object :self "INTERSECT" :self (java-new :self "(~String;I)V" (dex-const-string "INTERSECT") 1))
    (dex-sput-object :self "UNION" :self (java-new :self "(~String;I)V" (dex-const-string "UNION") 2))
    (dex-sput-object :self "XOR" :self (java-new :self "(~String;I)V" (dex-const-string "XOR") 3))
    (dex-sput-object :self "REVERSE_DIFFERENCE"
      :self (java-new :self "(~String;I)V" (dex-const-string "REVERSE_DIFFERENCE") 4))
    (dex-sput-object :self "REPLACE" :self (java-new :self "(~String;I)V" (dex-const-string "REPLACE") 5))
    (let ((%values (dex-new-array "[~Region$Op;" 6)))
      (dex-aput-object %values 0 (dex-sget-object :self "DIFFERENCE" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "INTERSECT" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "UNION" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "XOR" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "REVERSE_DIFFERENCE" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "REPLACE" :self))
      (java-sput "$VALUES" %values))))
(java-class "Landroid/graphics/RegionIterator;"
  (:super "~Object;" :access (:public) :source t)
  (:field "bounds" "~Rect;" (:private :final))
  (:field "done" "Z" (:private))
  (:method "<init>" "(~Region;)V" (region) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bounds" (java-new "~Rect;" "()V"))
    (java-set-field "done" (b2i (not (dex-if-nez (dex-invoke-virtual region "~Region;" "getBounds" "(~Rect;)Z"
                                                   (java-field "bounds")))))))
  (:method "next" "(~Rect;)Z" (r) (:public :final)
    (when (dex-if-eqz r)
      (dex-throw (java-new "Ljava/lang/NullPointerException;" "(~String;)V"
                   (dex-const-string "The Rect must be provided"))))
    (when (dex-if-nez (java-field "done")) (java-return 0))
    (dex-invoke-virtual r "~Rect;" "set" "(~Rect;)V" (java-field "bounds"))
    (java-set-field "done" 1)
    (java-return 1)))
(java-class "~RenderEffect;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "createBlurEffect" "(FF~Shader$TileMode;)~RenderEffect;" (radius-x radius-y edge-treatment)
      (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createBlurEffect" "(FF~RenderEffect;~Shader$TileMode;)~RenderEffect;"
      (radius-x radius-y input edge-treatment) (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createOffsetEffect" "(FF)~RenderEffect;" (offset-x offset-y) (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createOffsetEffect" "(FF~RenderEffect;)~RenderEffect;" (offset-x offset-y input) (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createColorFilterEffect" "(~ColorFilter;)~RenderEffect;" (color-filter) (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createColorFilterEffect" "(~ColorFilter;~RenderEffect;)~RenderEffect;"
      (color-filter render-effect) (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createChainEffect" "(~RenderEffect;~RenderEffect;)~RenderEffect;" (outer inner) (:public :static)
    (java-return (java-new :self "()V")))
  (:method "createShaderEffect" "(~Shader;)~RenderEffect;" (shader) (:public :static)
    (java-return (java-new :self "()V"))))
(java-class "~RenderNode;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "name" "~String;" (:private :final))
  (:fields "~DisplayList;" (:private) "list" "recording")
  (:field "canvas" "~RecordingCanvas;" (:private))
  (:fields "I" (:private) "left" "top" "right" "bottom")
  (:fields "F" (:private) "alpha" "translationX" "translationY" "translationZ" "elevation" "scaleX" "scaleY"
    "rotationX" "rotationY" "rotationZ" "pivotX" "pivotY" "cameraDistance")
  (:fields "Z" (:private) "pivotSet" "clipToBounds" "clipToOutline" "overlapping" "compositing" "forceDark")
  (:field "outline" "~Outline;" (:private :final))
  (:field "clipRect" "~Rect;" (:private :final))
  (:field "hasClipRect" "Z" (:private))
  (:fields "I" (:private) "ambientShadow" "spotShadow")
  (:field "uniqueId" "J" (:private))
  (:field "nextId" "J" (:private :static))
  (:field "animationMatrix" "~Matrix;" (:private))
  (:field "renderEffect" "~RenderEffect;" (:private))
  (:field "positionListener" "~RenderNode$PositionUpdateListener;" (:private))
  (:method "<init>" "(~String;)V" (name) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "alpha" (dex-int-to-float 1))
    (java-set-field "scaleX" (dex-int-to-float 1))
    (java-set-field "scaleY" (dex-int-to-float 1))
    (java-set-field "cameraDistance" (dex-int-to-float 8))
    (java-set-field "clipToBounds" 1)
    (java-set-field "overlapping" 1)
    (java-set-field "forceDark" 1)
    (java-set-field "outline" (java-new "~Outline;" "()V"))
    (java-set-field "clipRect" (java-new "~Rect;" "()V"))
    (java-set-field "ambientShadow" -16777216)
    (java-set-field "spotShadow" -16777216)
    (java-set-field "name" name)
    (let ((%monitor-1 (dex-const-class :self)))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (java-set-field "uniqueId"
          (let* ((%old-2 (java-sget "nextId")) (%new-3 (dex-add-long %old-2 1)))
            (java-sput "nextId" %new-3)
            %old-2))
        (dex-monitor-exit %monitor-1))))
  (:method "ofList" "(~DisplayList;)~RenderNode;" (list) (:public :static)
    (let ((n (java-new :self "(~String;)V" (dex-const-string "picture"))))
      (dex-iput-object n :self "list" "~DisplayList;" list)
      (dex-iput-boolean n :self "clipToBounds" "Z" 0)
      (java-return n)))
  (:method "create" "(~String;~Object;)~RenderNode;" (name animation-host) (:public :static)
    (java-return (java-new :self "(~String;)V" name)))
  (:method "beginRecording" "(II)~RecordingCanvas;" (width height) (:public)
    (when (and (dex-if-nez (java-field "canvas")) (dex-if-nez (java-field "recording")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Recording currently in progress - missing #endRecording() call?"))))
    (java-set-field "recording" (java-new "~DisplayList;" "()V"))
    (if (dex-if-eqz (java-field "canvas"))
      (java-set-field "canvas" (java-new "~RecordingCanvas;" "(~RenderNode;~DisplayList;II)V" this
                                 (java-field "recording") width height))
      (dex-invoke-virtual (java-field "canvas") "~RecordingCanvas;" "restart" "(~DisplayList;II)V"
        (java-field "recording") width height))
    (java-return (java-field "canvas")))
  (:method "beginRecording" "()~RecordingCanvas;" () (:public)
    (java-return (dex-invoke-virtual this :self "beginRecording" "(II)~RecordingCanvas;"
                   (java-self "getWidth" this) (java-self "getHeight" this))))
  (:method "endRecording" "()V" () (:public)
    (when (dex-if-eqz (java-field "recording"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "No recording in progress, forgot to call #beginRecording()?"))))
    (dex-invoke-virtual (java-field "recording") "~DisplayList;" "finish" "()V")
    (java-set-field "list" (java-field "recording"))
    (java-set-field "recording" 0))
  (:method "hasDisplayList" "()Z" () (:public) (java-return (b2i (dex-if-nez (java-field "list")))))
  (:method "discardDisplayList" "()V" () (:public) (java-set-field "list" 0))
  (:get "displayList" "list")
  (:method "setPosition" "(IIII)Z" (left top right bottom) (:public)
    (when (and
            (and
              (and (dex-if-eq (java-field "left") left) (dex-if-eq (java-field "top") top))
              (dex-if-eq (java-field "right") right))
            (dex-if-eq (java-field "bottom") bottom))
      (java-return 0))
    (java-set-field "left" left)
    (java-set-field "top" top)
    (java-set-field "right" right)
    (java-set-field "bottom" bottom)
    (java-return 1))
  (:method "setPosition" "(~Rect;)Z" (r) (:public)
    (java-return (dex-invoke-virtual this :self "setPosition" "(IIII)Z" (dex-iget r "~Rect;" "left" "I")
                   (dex-iget r "~Rect;" "top" "I") (dex-iget r "~Rect;" "right" "I")
                   (dex-iget r "~Rect;" "bottom" "I"))))
  (:method "setLeftTopRightBottom" "(IIII)Z" (l t% r b) (:public)
    (java-return (dex-invoke-virtual this :self "setPosition" "(IIII)Z" l t% r b)))
  (:method "offsetLeftAndRight" "(I)Z" (offset) (:public)
    (when (dex-if-eqz offset) (java-return 0))
    (java-set-field "left" (dex-add-int (java-field "left") offset))
    (java-set-field "right" (dex-add-int (java-field "right") offset))
    (java-return 1))
  (:method "offsetTopAndBottom" "(I)Z" (offset) (:public)
    (when (dex-if-eqz offset) (java-return 0))
    (java-set-field "top" (dex-add-int (java-field "top") offset))
    (java-set-field "bottom" (dex-add-int (java-field "bottom") offset))
    (java-return 1))
  (:get "getLeft" "left")
  (:get "getTop" "top")
  (:get "getRight" "right")
  (:get "getBottom" "bottom")
  (:method "getWidth" "()I" () (:public) (java-return (dex-sub-int (java-field "right") (java-field "left"))))
  (:method "getHeight" "()I" () (:public)
    (java-return (dex-sub-int (java-field "bottom") (java-field "top"))))
  (:get "getUniqueId" "uniqueId")
  (:get "getName" "name")
  (:method "setAlpha" "(F)Z" (alpha) (:public) (java-set-field "alpha" alpha) (java-return 1))
  (:get "getAlpha" "alpha")
  (:method "setTranslationX" "(F)Z" (v) (:public) (java-set-field "translationX" v) (java-return 1))
  (:get "getTranslationX" "translationX")
  (:method "setTranslationY" "(F)Z" (v) (:public) (java-set-field "translationY" v) (java-return 1))
  (:get "getTranslationY" "translationY")
  (:method "setTranslationZ" "(F)Z" (v) (:public) (java-set-field "translationZ" v) (java-return 1))
  (:get "getTranslationZ" "translationZ")
  (:method "setElevation" "(F)Z" (v) (:public) (java-set-field "elevation" v) (java-return 1))
  (:get "getElevation" "elevation")
  (:method "setScaleX" "(F)Z" (v) (:public) (java-set-field "scaleX" v) (java-return 1))
  (:get "getScaleX" "scaleX")
  (:method "setScaleY" "(F)Z" (v) (:public) (java-set-field "scaleY" v) (java-return 1))
  (:get "getScaleY" "scaleY")
  (:method "setRotationX" "(F)Z" (v) (:public) (java-set-field "rotationX" v) (java-return 1))
  (:get "getRotationX" "rotationX")
  (:method "setRotationY" "(F)Z" (v) (:public) (java-set-field "rotationY" v) (java-return 1))
  (:get "getRotationY" "rotationY")
  (:method "setRotationZ" "(F)Z" (v) (:public) (java-set-field "rotationZ" v) (java-return 1))
  (:get "getRotationZ" "rotationZ")
  (:method "setPivotX" "(F)Z" (v) (:public)
    (java-set-field "pivotX" v)
    (java-set-field "pivotSet" 1)
    (java-return 1))
  (:method "getPivotX" "()F" () (:public)
    (java-return (if (dex-if-nez (java-field "pivotSet"))
                   (java-field "pivotX")
                   (dex-div-float (dex-int-to-float (java-self "getWidth" this)) (dex-const-float #x40000000)))))
  (:method "setPivotY" "(F)Z" (v) (:public)
    (java-set-field "pivotY" v)
    (java-set-field "pivotSet" 1)
    (java-return 1))
  (:method "getPivotY" "()F" () (:public)
    (java-return (if (dex-if-nez (java-field "pivotSet"))
                   (java-field "pivotY")
                   (dex-div-float (dex-int-to-float (java-self "getHeight" this)) (dex-const-float #x40000000)))))
  (:get "isPivotExplicitlySet" "pivotSet")
  (:method "resetPivot" "()Z" () (:public) (java-set-field "pivotSet" 0) (java-return 1))
  (:method "setCameraDistance" "(F)Z" (distance) (:public)
    (java-set-field "cameraDistance" distance)
    (java-return 1))
  (:get "getCameraDistance" "cameraDistance")
  (:method "setClipToBounds" "(Z)Z" (clip) (:public) (java-set-field "clipToBounds" clip) (java-return 1))
  (:get "getClipToBounds" "clipToBounds")
  (:method "setClipToOutline" "(Z)Z" (clip) (:public) (java-set-field "clipToOutline" clip) (java-return 1))
  (:get "getClipToOutline" "clipToOutline")
  (:method "setClipRect" "(~Rect;)Z" (rect) (:public)
    (java-set-field "hasClipRect" (b2i (dex-if-nez rect)))
    (when (dex-if-nez rect) (dex-invoke-virtual (java-field "clipRect") "~Rect;" "set" "(~Rect;)V" rect))
    (java-return 1))
  (:method "setOutline" "(~Outline;)Z" (o) (:public)
    (if (dex-if-eqz o)
      (dex-invoke-virtual (java-field "outline") "~Outline;" "setEmpty" "()V")
      (dex-invoke-virtual (java-field "outline") "~Outline;" "set" "(~Outline;)V" o))
    (java-return 1))
  (:method "hasShadow" "()Z" () (:public)
    (java-return (b2i (and
                        (and
                          (not (dex-if-nez (dex-invoke-virtual (java-field "outline") "~Outline;" "isEmpty"
                                             "()Z")))
                          (dex-if-nez (dex-cmpl-float
                                        (dex-invoke-virtual (java-field "outline") "~Outline;" "getAlpha"
                                          "()F") (dex-int-to-float 0))))
                        (dex-if-gtz (dex-cmpl-float (java-self "getZ" this) (dex-int-to-float 0)))))))
  (:method "setSpotShadowColor" "(I)Z" (color) (:public) (java-set-field "spotShadow" color) (java-return 1))
  (:get "getSpotShadowColor" "spotShadow")
  (:method "setAmbientShadowColor" "(I)Z" (color) (:public)
    (java-set-field "ambientShadow" color)
    (java-return 1))
  (:get "getAmbientShadowColor" "ambientShadow")
  (:method "setHasOverlappingRendering" "(Z)Z" (overlapping) (:public)
    (java-set-field "overlapping" overlapping)
    (java-return 1))
  (:get "hasOverlappingRendering" "overlapping")
  (:method "setUseCompositingLayer" "(Z~Paint;)Z" (force-to-layer paint) (:public)
    (java-set-field "compositing" force-to-layer)
    (java-return 1))
  (:get "getUseCompositingLayer" "compositing")
  (:method "setRenderEffect" "(~RenderEffect;)Z" (effect) (:public)
    (java-set-field "renderEffect" effect)
    (java-return 1))
  (:method "setForceDarkAllowed" "(Z)Z" (allow) (:public) (java-set-field "forceDark" allow) (java-return 1))
  (:get "isForceDarkAllowed" "forceDark")
  (:method "setProjectBackwards" "(Z)Z" (should-project) (:public) (java-return 1))
  (:method "setProjectionReceiver" "(Z)Z" (should-receive) (:public) (java-return 1))
  (:method "setAnimationMatrix" "(~Matrix;)Z" (matrix) (:public)
    (java-set-field "animationMatrix" (if (dex-if-nez matrix) (java-new "~Matrix;" "(~Matrix;)V" matrix) 0))
    (java-return 1))
  (:get "getAnimationMatrix" "animationMatrix")
  (:method "getZ" "()F" () (:public)
    (java-return (dex-add-float (java-field "elevation") (java-field "translationZ"))))
  (:set "addPositionUpdateListener" "positionListener" listener)
  (:method "removePositionUpdateListener" "(~RenderNode$PositionUpdateListener;)V" (listener) (:public)
    (when (dex-if-eq (java-field "positionListener") listener) (java-set-field "positionListener" 0)))
  (:method "hasIdentityMatrix" "()Z" () (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (and
                                  (dex-if-eqz (dex-cmpl-float (java-field "translationX") (dex-int-to-float 0)))
                                  (dex-if-eqz (dex-cmpl-float (java-field "translationY") (dex-int-to-float 0))))
                                (dex-if-eqz (dex-cmpl-float (java-field "scaleX") (dex-int-to-float 1))))
                              (dex-if-eqz (dex-cmpl-float (java-field "scaleY") (dex-int-to-float 1))))
                            (dex-if-eqz (dex-cmpl-float (java-field "rotationX") (dex-int-to-float 0))))
                          (dex-if-eqz (dex-cmpl-float (java-field "rotationY") (dex-int-to-float 0))))
                        (dex-if-eqz (dex-cmpl-float (java-field "rotationZ") (dex-int-to-float 0)))))))
  (:method "computeApproximateMemoryUsage" "()J" () (:public) (java-return (dex-int-to-long 0)))
  (:method "computeApproximateMemoryAllocated" "()J" () (:public) (java-return (dex-int-to-long 0)))
  (:get "isForceDarkAllowedInternal" "forceDark")
  (:method "getMatrix" "(~Matrix;)V" (out) (:public)
    (dex-invoke-virtual out "~Matrix;" "reset" "()V")
    (let ((px (java-self "getPivotX" this)))
      (let ((py (java-self "getPivotY" this)))
        (dex-invoke-virtual out "~Matrix;" "setTranslate" "(FF)V" (dex-neg-float px) (dex-neg-float py))
        (dex-invoke-virtual out "~Matrix;" "postScale" "(FF)Z" (java-field "scaleX") (java-field "scaleY"))
        (when (dex-if-nez (dex-cmpl-float (java-field "rotationZ") (dex-int-to-float 0)))
          (dex-invoke-virtual out "~Matrix;" "postRotate" "(F)Z" (java-field "rotationZ")))
        (when (or
                (dex-if-nez (dex-cmpl-float (java-field "rotationX") (dex-int-to-float 0)))
                (dex-if-nez (dex-cmpl-float (java-field "rotationY") (dex-int-to-float 0))))
          (dex-invoke-virtual out "~Matrix;" "postScale" "(FF)Z"
            (dex-double-to-float (dex-invoke-static "~Math;" "cos" "(D)D"
                                   (dex-invoke-static "~Math;" "toRadians" "(D)D"
                                     (dex-float-to-double (java-field "rotationY")))))
            (dex-double-to-float (dex-invoke-static "~Math;" "cos" "(D)D"
                                   (dex-invoke-static "~Math;" "toRadians" "(D)D"
                                     (dex-float-to-double (java-field "rotationX")))))))
        (dex-invoke-virtual out "~Matrix;" "postTranslate" "(FF)Z"
          (dex-add-float px (java-field "translationX")) (dex-add-float py (java-field "translationY")))
        (when (dex-if-nez (java-field "animationMatrix"))
          (dex-invoke-virtual out "~Matrix;" "preConcat" "(~Matrix;)Z" (java-field "animationMatrix"))))))
  (:method "getInverseMatrix" "(~Matrix;)V" (out) (:public)
    (let ((m (java-new "~Matrix;" "()V")))
      (java-self "getMatrix" this m)
      (when (not (dex-if-nez (dex-invoke-virtual m "~Matrix;" "invert" "(~Matrix;)Z" out)))
        (dex-invoke-virtual out "~Matrix;" "reset" "()V"))))
  (:method "transformInParent" "(~Matrix;)V" (out) (:public)
    (java-self "getMatrix" this out)
    (dex-invoke-virtual out "~Matrix;" "postTranslate" "(FF)Z" (dex-int-to-float (java-field "left"))
      (dex-int-to-float (java-field "top"))))
  (:get "outline" "outline")
  (:get "hasClipRect" "hasClipRect")
  (:get "clipRect" "clipRect")
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "RenderNode{" ("~String;" (java-field "name")) " " ("I" (java-field "left")) ","
                   ("I" (java-field "top")) "-" ("I" (java-field "right")) "," ("I" (java-field "bottom")) "}")))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "nextId" (dex-int-to-long 1))))
(java-class "~RenderNode$PositionUpdateListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RenderNode;")
  (:method "positionChanged" "(JIIII)V" (frame-number left top right bottom) (:public :abstract))
  (:method "positionChanged" "(JIIIIIIII)V"
      (frame-number left top right bottom clip-left clip-top clip-right clip-bottom) (:public)
    (dex-invoke-interface this :self "positionChanged" "(JIIII)V" frame-number left top right bottom))
  (:method "positionLost" "(J)V" (frame-number) (:public :abstract)))
(java-class "~Shader;"
  (:super "~Object;" :access (:public) :source t)
  (:field "kind" "I")
  (:field "points" "[F")
  (:field "colors" "[I")
  (:field "positions" "[F")
  (:field "tile" "~Shader$TileMode;")
  (:field "tileY" "~Shader$TileMode;")
  (:field "bitmap" "~Bitmap;")
  (:field "local" "~Matrix;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "points" (dex-new-array "[F" 0))
    (java-set-field "colors" (dex-new-array "[I" 0))
    (java-set-field "tile" (dex-sget-object "~Shader$TileMode;" "CLAMP" "~Shader$TileMode;"))
    (java-set-field "tileY" (dex-sget-object "~Shader$TileMode;" "CLAMP" "~Shader$TileMode;"))
    (java-set-field "local" (java-new "~Matrix;" "()V")))
  (:method "getLocalMatrix" "(~Matrix;)Z" (out) (:public)
    (dex-invoke-virtual out "~Matrix;" "set" "(~Matrix;)V" (java-field "local"))
    (java-return (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "local") "~Matrix;" "isIdentity" "()Z"))))))
  (:method "setLocalMatrix" "(~Matrix;)V" (m) (:public)
    (dex-invoke-virtual (java-field "local") "~Matrix;" "set" "(~Matrix;)V" m))
  (:get "localMatrix" "local" ())
  (:method "argb" "([J)[I" (colors) (:static)
    (let ((out (dex-new-array "[I" (dex-array-length colors))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length colors)) (setq i (dex-add-int i 1)))
          (let* ((%array-3 out) (%index-4 i))
            (dex-aput %array-3 %index-4 (dex-invoke-static "~Color;" "toArgb" "(J)I" (dex-aget-wide colors i))))))
      (java-return out))))
(java-class "~Shader$TileMode;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Shader;")
  (:enums "CLAMP" "REPEAT" "MIRROR" "DECAL")
  (:field "$VALUES" "[~Shader$TileMode;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "CLAMP" :self (java-new :self "(~String;I)V" (dex-const-string "CLAMP") 0))
    (dex-sput-object :self "REPEAT" :self (java-new :self "(~String;I)V" (dex-const-string "REPEAT") 1))
    (dex-sput-object :self "MIRROR" :self (java-new :self "(~String;I)V" (dex-const-string "MIRROR") 2))
    (dex-sput-object :self "DECAL" :self (java-new :self "(~String;I)V" (dex-const-string "DECAL") 3))
    (let ((%values (dex-new-array "[~Shader$TileMode;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "CLAMP" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "REPEAT" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "MIRROR" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "DECAL" :self))
      (java-sput "$VALUES" %values))))
(java-class "~SurfaceTexture;"
  (:super "~Object;" :access (:public) :source t)
  (:field "texName" "I" (:private))
  (:fields "Z" (:private) "released" "attached")
  (:fields "I" (:private) "width" "height")
  (:field "listener" "~SurfaceTexture$OnFrameAvailableListener;" (:private))
  (:method "<init>" "(I)V" (tex-name) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(IZ)V" tex-name 0))
  (:method "<init>" "(IZ)V" (tex-name single-buffer-mode) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" 1)
    (java-set-field "height" 1)
    (java-set-field "texName" tex-name)
    (java-set-field "attached" 1))
  (:method "<init>" "(Z)V" (single-buffer-mode) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" 1)
    (java-set-field "height" 1)
    (java-set-field "attached" 0))
  (:set "setOnFrameAvailableListener" "listener" listener)
  (:method "setOnFrameAvailableListener" "(~SurfaceTexture$OnFrameAvailableListener;~Handler;)V"
      (listener handler) (:public)
    (java-set-field "listener" listener))
  (:method "setDefaultBufferSize" "(II)V" (width height) (:public)
    (java-set-field "width" width)
    (java-set-field "height" height))
  (:method "updateTexImage" "()V" () (:public)
    (when (dex-if-nez (java-field "released"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "updateTexImage on a released SurfaceTexture"))))
    (when (not (dex-if-nez (java-field "attached")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "updateTexImage on a SurfaceTexture not attached to a context")))))
  (:method "releaseTexImage" "()V" () (:public))
  (:method "detachFromGLContext" "()V" () (:public)
    (when (not (dex-if-nez (java-field "attached")))
      (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                   (dex-const-string "Error during detachFromGLContext (see logcat for details)"))))
    (java-set-field "attached" 0))
  (:method "attachToGLContext" "(I)V" (tex-name) (:public)
    (when (dex-if-nez (java-field "attached"))
      (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                   (dex-const-string "Error during attachToGLContext (see logcat for details)"))))
    (java-set-field "texName" tex-name)
    (java-set-field "attached" 1))
  (:method "getTransformMatrix" "([F)V" (mtx) (:public)
    (when (dex-if-ne (dex-array-length mtx) 16) (dex-throw (java-new "~IllegalArgumentException;" "()V")))
    (dex-invoke-static "~Arrays;" "fill" "([FF)V" mtx (dex-int-to-float 0))
    (let* ((%array-1 mtx) (%index-2 0))
      (dex-aput %array-1 %index-2
        (let* ((%array-9 mtx) (%index-10 5))
          (let ((%value-11 (let* ((%array-6 mtx) (%index-7 10))
                             (let ((%value-8 (let* ((%array-3 mtx) (%index-4 15))
                                               (let ((%value-5 (dex-int-to-float 1)))
                                                 (dex-aput %array-3 %index-4 %value-5)
                                                 %value-5))))
                               (dex-aput %array-6 %index-7 %value-8)
                               %value-8))))
            (dex-aput %array-9 %index-10 %value-11)
            %value-11)))))
  (:method "getTimestamp" "()J" () (:public) (java-return (dex-int-to-long 0)))
  (:method "getDataSpace" "()J" () (:public) (java-return (dex-int-to-long 0)))
  (:method "release" "()V" () (:public) (java-set-field "released" 1))
  (:get "isReleased" "released"))
(java-class "~SurfaceTexture$OnFrameAvailableListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~SurfaceTexture;")
  (:method "onFrameAvailable" "(~SurfaceTexture;)V" (surface-texture) (:public :abstract)))
(java-class "Landroid/graphics/SurfaceTexture$OutOfResourcesException;"
  (:super "~Exception;" :access (:public :static) :source t :outer "~SurfaceTexture;")
  (:super-init "()V" ())
  (:super-init "(~String;)V" (name)))
(java-class "~SweepGradient;"
  (:super "~Shader;" :access (:public) :source t)
  (:method "<init>" "(FF[I[F)V" (cx cy colors positions) (:public :constructor)
    (dex-invoke-direct this "~Shader;" "<init>" "()V")
    (dex-iput this "~Shader;" "kind" "I" 3)
    (dex-iput-object this "~Shader;" "points" "[F" (java-array "[F" cx cy))
    (dex-iput-object this "~Shader;" "colors" "[I"
      (dex-check-cast "[I" (dex-invoke-virtual colors "[I" "clone" "()~Object;")))
    (dex-iput-object this "~Shader;" "positions" "[F"
      (if (dex-if-nez positions)
        (dex-check-cast "[F" (dex-invoke-virtual positions "[F" "clone" "()~Object;"))
        0)))
  (:method "<init>" "(FF[J[F)V" (cx cy colors positions) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FF[I[F)V" cx cy
      (dex-invoke-static "~Shader;" "argb" "([J)[I" colors) positions))
  (:method "<init>" "(FFII)V" (cx cy color0 color1) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FF[I[F)V" cx cy (java-array "[I" color0 color1) 0))
  (:method "<init>" "(FFJJ)V" (cx cy color0 color1) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(FF[I[F)V" cx cy
      (java-array "[I" (dex-invoke-static "~Color;" "toArgb" "(J)I" color0)
        (dex-invoke-static "~Color;" "toArgb" "(J)I" color1)) 0)))
(java-class "~Typeface;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("NORMAL" 0) ("BOLD" 1) ("ITALIC" 2) ("BOLD_ITALIC" 3))
  (:fields "~Typeface;" (:public :static :final) "DEFAULT" "DEFAULT_BOLD" "SANS_SERIF" "SERIF" "MONOSPACE")
  (:field "font" "I" (:private))
  (:field "weight" "I" (:private :final))
  (:field "italic" "Z" (:private :final))
  (:field "family" "~String;" (:private :final))
  (:method "<init>" "(IIZ~String;)V" (font weight italic family) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "font" font)
    (java-set-field "weight" weight)
    (java-set-field "italic" italic)
    (java-set-field "family" family))
  (:method "font" "()I" () (:public)
    (when (dex-if-eqz (java-field "font"))
      (java-set-field "font" (dex-invoke-static "~Text;" "defaultFont" "()I")))
    (java-return (java-field "font")))
  (:method "getStyle" "()I" () (:public)
    (java-return (dex-or-int (if (dex-if-ge (java-field "weight") 600) (java-sget "BOLD") 0)
                   (if (dex-if-nez (java-field "italic")) (java-sget "ITALIC") 0))))
  (:method "isBold" "()Z" () (:public :final) (java-return (b2i (dex-if-ge (java-field "weight") 600))))
  (:get "isItalic" "italic" (:public :final))
  (:get "getWeight" "weight")
  (:get "getSystemFontFamilyName" "family")
  (:method "create" "(~String;I)~Typeface;" (family-name style) (:public :static)
    (java-return (java-new :self "(IIZ~String;)V" 0
                   (if (dex-if-nez (dex-and-int style (java-sget "BOLD"))) 700 400)
                   (b2i (dex-if-nez (dex-and-int style (java-sget "ITALIC"))))
                   (if (dex-if-nez family-name) family-name (dex-const-string "sans-serif")))))
  (:method "create" "(~Typeface;I)~Typeface;" (family style) (:public :static)
    (let ((base (if (dex-if-nez family) family (dex-sget-object :self "DEFAULT" :self))))
      (java-return (java-new :self "(IIZ~String;)V" (dex-iget base :self "font" "I")
                     (if (dex-if-nez (dex-and-int style (java-sget "BOLD"))) 700 400)
                     (b2i (dex-if-nez (dex-and-int style (java-sget "ITALIC"))))
                     (dex-iget-object base :self "family" "~String;")))))
  (:method "create" "(~Typeface;IZ)~Typeface;" (family weight italic) (:public :static)
    (let ((base (if (dex-if-nez family) family (dex-sget-object :self "DEFAULT" :self))))
      (java-return (java-new :self "(IIZ~String;)V" (dex-iget base :self "font" "I") weight italic
                     (dex-iget-object base :self "family" "~String;")))))
  (:method "defaultFromStyle" "(I)~Typeface;" (style) (:public :static)
    (java-return (dex-invoke-static :self "create" "(~Typeface;I)~Typeface;"
                   (dex-sget-object :self "DEFAULT" :self) style)))
  (:method "createFromAsset" "(~AssetManager;~String;)~Typeface;" (mgr path) (:public :static)
    (java-return (dex-invoke-virtual (java-new "~Typeface$Builder;" "(~AssetManager;~String;)V" mgr path)
                   "~Typeface$Builder;" "build" "()~Typeface;")))
  (:method "createFromFile" "(~File;)~Typeface;" (file) (:public :static)
    (java-return (dex-invoke-virtual (java-new "~Typeface$Builder;" "(~File;)V" file) "~Typeface$Builder;"
                   "build" "()~Typeface;")))
  (:method "createFromFile" "(~String;)~Typeface;" (path) (:public :static)
    (java-return (dex-invoke-virtual
                   (java-new "~Typeface$Builder;" "(~File;)V" (java-new "~File;" "(~String;)V" path))
                   "~Typeface$Builder;" "build" "()~Typeface;")))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((t% 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (java-instance t% :self o)
                                  (dex-if-eq (dex-iget t% :self "font" "I") (java-field "font")))
                                (dex-if-eq (dex-iget t% :self "weight" "I") (java-field "weight")))
                              (dex-if-eq (dex-iget-boolean t% :self "italic" "Z") (java-field "italic")))
                            (dex-if-nez (dex-invoke-virtual (dex-iget-object t% :self "family" "~String;")
                                          "~String;" "equals" "(~Object;)Z" (java-field "family")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int (dex-add-int (dex-mul-int (java-field "font") 31) (java-field "weight")) 2)
                   (if (dex-if-nez (java-field "italic")) 1 0))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "DEFAULT"
      :self (java-new :self "(IIZ~String;)V" 0 400 0 (dex-const-string "sans-serif")))
    (dex-sput-object :self "DEFAULT_BOLD"
      :self (java-new :self "(IIZ~String;)V" 0 700 0 (dex-const-string "sans-serif")))
    (dex-sput-object :self "SANS_SERIF" :self (dex-sget-object :self "DEFAULT" :self))
    (dex-sput-object :self "SERIF" :self (java-new :self "(IIZ~String;)V" 0 400 0 (dex-const-string "serif")))
    (dex-sput-object :self "MONOSPACE"
      :self (java-new :self "(IIZ~String;)V" 0 400 0 (dex-const-string "monospace")))))
(java-class "~Typeface$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~Typeface;")
  (:field "path" "~String;" (:private))
  (:fields "I" (:private) "index" "weight" "italic")
  (:field "data" "[B" (:private))
  (:field "fallback" "~String;" (:private))
  (:method "<init>" "(~File;)V" (path) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" -1)
    (java-set-field "italic" -1)
    (java-set-field "path" (dex-invoke-virtual path "~File;" "getPath" "()~String;")))
  (:method "<init>" "(~FileDescriptor;)V" (fd) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" -1)
    (java-set-field "italic" -1)
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "snx: Typeface.Builder of a descriptor"))))
  (:method "<init>" "(~String;)V" (path) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" -1)
    (java-set-field "italic" -1)
    (java-set-field "path" path))
  (:method "<init>" "(~AssetManager;~String;)V" (assets path) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" -1)
    (java-set-field "italic" -1)
    (java-set-field "data" (dex-invoke-static "~Apk;" "read" "(~String;)[B"
                             (java-string "assets/" ("~String;" path)))))
  (:method "<init>" "(~AssetManager;~String;ZI)V" (assets path is-asset cookie) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" -1)
    (java-set-field "italic" -1)
    (java-set-field "data" (dex-invoke-static "~Apk;" "read" "(~String;)[B"
                             (if (dex-if-nez is-asset) (java-string "assets/" ("~String;" path)) path))))
  (:method "setWeight" "(I)~Typeface$Builder;" (weight) (:public)
    (java-set-field "weight" weight)
    (java-return this))
  (:method "setItalic" "(Z)~Typeface$Builder;" (italic) (:public)
    (java-set-field "italic" (if (dex-if-nez italic) 1 0))
    (java-return this))
  (:method "setTtcIndex" "(I)~Typeface$Builder;" (ttc-index) (:public)
    (java-set-field "index" ttc-index)
    (java-return this))
  (:method "setFontVariationSettings" "(~String;)~Typeface$Builder;" (settings) (:public) (java-return this))
  (:method "setFontVariationSettings" "([~FontVariationAxis;)~Typeface$Builder;" (axes) (:public)
    (java-return this))
  (:method "setFallback" "(~String;)~Typeface$Builder;" (family-name) (:public)
    (java-set-field "fallback" family-name)
    (java-return this))
  (:method "build" "()~Typeface;" () (:public)
    (let ((file (java-field "path")))
      (when (dex-if-nez (java-field "data"))
        (setq file (dex-invoke-static "~Font;" "spill" "([B)~String;" (java-field "data"))))
      (let ((handle (if (dex-if-nez file)
                      (dex-invoke-static "~Text;" "loadFont" "(~String;I)I" file (java-field "index"))
                      0)))
        (when (dex-if-eqz handle)
          (java-return (if (dex-if-nez (java-field "fallback"))
                         (dex-invoke-static "~Typeface;" "create" "(~String;I)~Typeface;"
                           (java-field "fallback") (dex-sget "~Typeface;" "NORMAL" "I"))
                         0)))
        (java-return (java-new "~Typeface;" "(IIZ~String;)V" handle
                       (if (dex-if-gez (java-field "weight")) (java-field "weight") 400)
                       (b2i (dex-if-eq (java-field "italic") 1)) (dex-const-string "custom")))))))
(java-class "~Typeface$CustomFallbackBuilder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~Typeface;")
  (:field "first" "~FontFamily;" (:private :final))
  (:field "style" "~FontStyle;" (:private))
  (:field "systemFallback" "~String;" (:private))
  (:method "<init>" "(~FontFamily;)V" (family) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "style" (java-new "~FontStyle;" "()V"))
    (java-set-field "first" family))
  (:method "setSystemFallback" "(~String;)~Typeface$CustomFallbackBuilder;" (family-name) (:public)
    (java-set-field "systemFallback" family-name)
    (java-return this))
  (:method "setStyle" "(~FontStyle;)~Typeface$CustomFallbackBuilder;" (style) (:public)
    (java-set-field "style" style)
    (java-return this))
  (:method "addCustomFallback" "(~FontFamily;)~Typeface$CustomFallbackBuilder;" (family) (:public)
    (java-return this))
  (:method "build" "()~Typeface;" () (:public)
    (let ((f (dex-invoke-virtual (java-field "first") "~FontFamily;" "getFont" "(I)~Font;" 0)))
      (let ((handle (if (dex-if-nez f) (dex-invoke-virtual f "~Font;" "handle" "()I") 0)))
        (java-return (java-new "~Typeface;" "(IIZ~String;)V" handle
                       (dex-invoke-virtual (java-field "style") "~FontStyle;" "getWeight" "()I")
                       (b2i (dex-if-eq
                              (dex-invoke-virtual (java-field "style") "~FontStyle;" "getSlant" "()I")
                              (dex-sget "~FontStyle;" "FONT_SLANT_ITALIC" "I")))
                       (if (dex-if-nez (java-field "systemFallback"))
                         (java-field "systemFallback")
                         (dex-const-string "custom"))))))))
(java-class "~Xfermode;"
  (:super "~Object;" :access (:public) :source t)
  (:field "mode" "~BlendMode;")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mode" (dex-sget-object "~BlendMode;" "SRC_OVER" "~BlendMode;"))))
(java-class "~AdaptiveIconDrawable;"
  (:super "~Drawable;" :interfaces ("~Drawable$Callback;") :access (:public) :source t)
  (:field "EXTRA_INSET_PERCENTAGE" "F" (:private :static :final) (dex-const-float #x3E800000))
  (:fields "~Drawable;" (:private) "background" "foreground")
  (:field "layer" "~Rect;" (:private :final))
  (:field "mask" "~Path;" (:private :final))
  (:field "alpha" "I" (:private))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "layer" (java-new "~Rect;" "()V"))
    (java-set-field "mask" (java-new "~Path;" "()V"))
    (java-set-field "alpha" 255))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~Drawable;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
      (java-loop ((dex-if-nez (dex-invoke-static "~DrawableXml;" "child" "(~XmlPullParser;I)Z" parser depth)))
        (let ((name (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;")))
          (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
                     "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                     (java-array "[I" 16843161))))
            (let ((d 0))
              (dex-try
                (setq d (dex-invoke-static "~DrawableXml;" "itemDrawable"
                          "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;~TypedArray;I)~Drawable;"
                          r parser attrs theme a 0))
                (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
              (when (dex-if-eqz d) (return-from continue))
              (if (dex-if-nez (dex-invoke-virtual name "~String;" "equals" "(~Object;)Z"
                                (dex-const-string "background")))
                (java-set-field "background" d)
                (if (dex-if-nez (dex-invoke-virtual name "~String;" "equals" "(~Object;)Z"
                                  (dex-const-string "foreground")))
                  (java-set-field "foreground" d)
                  (return-from continue)))
              (dex-invoke-virtual d "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)))))
      (java-self "onBoundsChange" this (dex-invoke-virtual this :self "getBounds" "()~Rect;"))))
  (:method "<init>" "(~Drawable;~Drawable;)V" (background-drawable foreground-drawable) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;~Drawable;~Drawable;)V" background-drawable
      foreground-drawable 0))
  (:method "<init>" "(~Drawable;~Drawable;~Drawable;)V"
      (background-drawable foreground-drawable monochrome-drawable) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "layer" (java-new "~Rect;" "()V"))
    (java-set-field "mask" (java-new "~Path;" "()V"))
    (java-set-field "alpha" 255)
    (java-set-field "background" background-drawable)
    (java-set-field "foreground" foreground-drawable)
    (when (dex-if-nez (java-field "background"))
      (dex-invoke-virtual (java-field "background") "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this))
    (when (dex-if-nez (java-field "foreground"))
      (dex-invoke-virtual (java-field "foreground") "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)))
  (:method "getExtraInsetFraction" "()F" () (:public :static)
    (java-return (java-sget "EXTRA_INSET_PERCENTAGE")))
  (:get "getBackground" "background")
  (:get "getForeground" "foreground")
  (:method "getMonochrome" "()~Drawable;" () (:public) (java-return 0))
  (:get "getIconMask" "mask")
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (let ((dx (dex-float-to-int (dex-mul-float
                                  (dex-int-to-float (dex-invoke-virtual bounds "~Rect;" "width" "()I"))
                                  (java-sget "EXTRA_INSET_PERCENTAGE")))))
      (let ((dy (dex-float-to-int (dex-mul-float
                                    (dex-int-to-float (dex-invoke-virtual bounds "~Rect;" "height" "()I"))
                                    (java-sget "EXTRA_INSET_PERCENTAGE")))))
        (dex-invoke-virtual (java-field "layer") "~Rect;" "set" "(IIII)V"
          (dex-sub-int (dex-iget bounds "~Rect;" "left" "I") dx)
          (dex-sub-int (dex-iget bounds "~Rect;" "top" "I") dy)
          (dex-add-int (dex-iget bounds "~Rect;" "right" "I") dx)
          (dex-add-int (dex-iget bounds "~Rect;" "bottom" "I") dy))
        (when (dex-if-nez (java-field "background"))
          (dex-invoke-virtual (java-field "background") "~Drawable;" "setBounds" "(~Rect;)V"
            (java-field "layer")))
        (when (dex-if-nez (java-field "foreground"))
          (dex-invoke-virtual (java-field "foreground") "~Drawable;" "setBounds" "(~Rect;)V"
            (java-field "layer")))
        (dex-invoke-virtual (java-field "mask") "~Path;" "reset" "()V")
        (dex-invoke-virtual (java-field "mask") "~Path;" "addOval" "(FFFF~Path$Direction;)V"
          (dex-int-to-float (dex-iget bounds "~Rect;" "left" "I"))
          (dex-int-to-float (dex-iget bounds "~Rect;" "top" "I"))
          (dex-int-to-float (dex-iget bounds "~Rect;" "right" "I"))
          (dex-int-to-float (dex-iget bounds "~Rect;" "bottom" "I"))
          (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;")))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "save" "()I")
    (dex-invoke-virtual canvas "~Canvas;" "clipPath" "(~Path;)Z" (java-field "mask"))
    (when (dex-if-nez (java-field "background"))
      (dex-invoke-virtual (java-field "background") "~Drawable;" "draw" "(~Canvas;)V" canvas))
    (when (dex-if-nez (java-field "foreground"))
      (dex-invoke-virtual (java-field "foreground") "~Drawable;" "draw" "(~Canvas;)V" canvas))
    (dex-invoke-virtual canvas "~Canvas;" "restore" "()V"))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (java-set-field "alpha" alpha)
    (when (dex-if-nez (java-field "background"))
      (dex-invoke-virtual (java-field "background") "~Drawable;" "setAlpha" "(I)V" alpha))
    (when (dex-if-nez (java-field "foreground"))
      (dex-invoke-virtual (java-field "foreground") "~Drawable;" "setAlpha" "(I)V" alpha)))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (when (dex-if-nez (java-field "background"))
      (dex-invoke-virtual (java-field "background") "~Drawable;" "setColorFilter" "(~ColorFilter;)V"
        color-filter))
    (when (dex-if-nez (java-field "foreground"))
      (dex-invoke-virtual (java-field "foreground") "~Drawable;" "setColorFilter" "(~ColorFilter;)V"
        color-filter)))
  (:method "getOpacity" "()I" () (:public) (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
  (:method "isStateful" "()Z" () (:public)
    (java-return (b2i (or
                        (and
                          (dex-if-nez (java-field "background"))
                          (dex-if-nez (dex-invoke-virtual (java-field "background") "~Drawable;" "isStateful"
                                        "()Z")))
                        (and
                          (dex-if-nez (java-field "foreground"))
                          (dex-if-nez (dex-invoke-virtual (java-field "foreground") "~Drawable;" "isStateful"
                                        "()Z")))))))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (let ((changed (b2i (and
                          (dex-if-nez (java-field "background"))
                          (dex-if-nez (dex-invoke-virtual (java-field "background") "~Drawable;" "setState"
                                        "([I)Z" state))))))
      (java-return (b2i (or
                          (and
                            (dex-if-nez (java-field "foreground"))
                            (dex-if-nez (dex-invoke-virtual (java-field "foreground") "~Drawable;" "setState"
                                          "([I)Z" state)))
                          (dex-if-nez changed))))))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (let ((w (dex-invoke-static "~Math;" "max" "(II)I"
               (if (dex-if-nez (java-field "background"))
                 (dex-invoke-virtual (java-field "background") "~Drawable;" "getIntrinsicWidth" "()I")
                 -1) (if (dex-if-nez (java-field "foreground"))
                       (dex-invoke-virtual (java-field "foreground") "~Drawable;" "getIntrinsicWidth" "()I")
                       -1))))
      (java-return (if (dex-if-ltz w)
                     -1
                     (dex-float-to-int (dex-div-float (dex-int-to-float w)
                                         (dex-add-float (dex-int-to-float 1)
                                           (dex-mul-float (dex-int-to-float 2)
                                             (java-sget "EXTRA_INSET_PERCENTAGE")))))))))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (let ((h (dex-invoke-static "~Math;" "max" "(II)I"
               (if (dex-if-nez (java-field "background"))
                 (dex-invoke-virtual (java-field "background") "~Drawable;" "getIntrinsicHeight" "()I")
                 -1) (if (dex-if-nez (java-field "foreground"))
                       (dex-invoke-virtual (java-field "foreground") "~Drawable;" "getIntrinsicHeight" "()I")
                       -1))))
      (java-return (if (dex-if-ltz h)
                     -1
                     (dex-float-to-int (dex-div-float (dex-int-to-float h)
                                         (dex-add-float (dex-int-to-float 1)
                                           (dex-mul-float (dex-int-to-float 2)
                                             (java-sget "EXTRA_INSET_PERCENTAGE")))))))))
  (:method "invalidateDrawable" "(~Drawable;)V" (who) (:public)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "scheduleDrawable" "(~Drawable;~Runnable;J)V" (who what when) (:public)
    (dex-invoke-virtual this :self "scheduleSelf" "(~Runnable;J)V" what when))
  (:method "unscheduleDrawable" "(~Drawable;~Runnable;)V" (who what) (:public)
    (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" what)))
(java-class "~Animatable;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "start" "()V" () (:public :abstract))
  (:method "stop" "()V" () (:public :abstract))
  (:method "isRunning" "()Z" () (:public :abstract)))
(java-class "~Animatable2;"
  (:super "~Object;" :interfaces ("~Animatable;") :access (:public :abstract :interface) :source t)
  (:method "registerAnimationCallback" "(~Animatable2$AnimationCallback;)V" (callback) (:public :abstract))
  (:method "unregisterAnimationCallback" "(~Animatable2$AnimationCallback;)Z" (callback) (:public :abstract))
  (:method "clearAnimationCallbacks" "()V" () (:public :abstract)))
(java-class "~Animatable2$AnimationCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~Animatable2;")
  (:super-init "()V" ())
  (:method "onAnimationStart" "(~Drawable;)V" (drawable) (:public))
  (:method "onAnimationEnd" "(~Drawable;)V" (drawable) (:public)))
(java-class "~AnimatedStateListDrawable;"
  (:super "~StateListDrawable;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "addState" "([I~Drawable;I)V" (state-set drawable id) (:public)
    (when (dex-if-eqz drawable)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Drawable must not be null"))))
    (dex-invoke-virtual this :self "addState" "([I~Drawable;)V" state-set drawable))
  (:method "addTransition" "(II~Drawable;Z)V" (from-id to-id transition reversible) (:public)
    (when (dex-if-eqz transition)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Transition drawable must not be null")))))
  (:method "addItem" "([I~Drawable;I)V" (states d id) () (java-self "addState" this states d id)))
(java-class "~AnimatedVectorDrawable;"
  (:super "~Drawable;" :interfaces ("~Animatable2;") :access (:public) :source t)
  (:field "callbacks" "~ArrayList;" (:private :final))
  (:field "running" "Z" (:private))
  (:field "vector" "~Drawable;" (:private))
  (:field "alpha" "I" (:private))
  (:field "filter" "~ColorFilter;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "callbacks" (java-new "~ArrayList;" "()V"))
    (java-set-field "alpha" 255))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~Drawable;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-array "[I" 16843161))))
      (dex-try
        (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 0))
          (progn
            (java-set-field "vector" (dex-invoke-static "~DrawableXml;" "drawableOf"
                                       "(~Resources;~TypedArray;I~Resources$Theme;)~Drawable;" r a 0 theme))
            (when (dex-if-nez (java-field "vector"))
              (progn
                (dex-invoke-virtual (java-field "vector") "~Drawable;" "setCallback" "(~Drawable$Callback;)V"
                  (java-new "~AnimatedVectorDrawable$1;" "(~AnimatedVectorDrawable;)V" this))
                (dex-invoke-virtual (java-field "vector") "~Drawable;" "setBounds" "(~Rect;)V"
                  (dex-invoke-virtual this :self "getBounds" "()~Rect;"))))))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
      (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (when (dex-if-nez (java-field "vector"))
      (dex-invoke-virtual (java-field "vector") "~Drawable;" "draw" "(~Canvas;)V" canvas)))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (when (dex-if-nez (java-field "vector"))
      (dex-invoke-virtual (java-field "vector") "~Drawable;" "setBounds" "(~Rect;)V" bounds)))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (java-return (b2i (and
                        (dex-if-nez (java-field "vector"))
                        (dex-if-nez (dex-invoke-virtual (java-field "vector") "~Drawable;" "setState" "([I)Z"
                                      state))))))
  (:method "isStateful" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "vector"))
                        (dex-if-nez (dex-invoke-virtual (java-field "vector") "~Drawable;" "isStateful" "()Z"))))))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "vector"))
                   (dex-invoke-virtual (java-field "vector") "~Drawable;" "getIntrinsicWidth" "()I")
                   -1)))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "vector"))
                   (dex-invoke-virtual (java-field "vector") "~Drawable;" "getIntrinsicHeight" "()I")
                   -1)))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (java-set-field "alpha" alpha)
    (when (dex-if-nez (java-field "vector"))
      (dex-invoke-virtual (java-field "vector") "~Drawable;" "setAlpha" "(I)V" alpha)))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-set-field "filter" color-filter)
    (when (dex-if-nez (java-field "vector"))
      (dex-invoke-virtual (java-field "vector") "~Drawable;" "setColorFilter" "(~ColorFilter;)V" color-filter)))
  (:get "getColorFilter" "filter")
  (:method "setTintList" "(~ColorStateList;)V" (tint) (:public)
    (when (dex-if-nez (java-field "vector"))
      (dex-invoke-virtual (java-field "vector") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:method "setTintMode" "(~PorterDuff$Mode;)V" (mode) (:public)
    (when (dex-if-nez (java-field "vector"))
      (dex-invoke-virtual (java-field "vector") "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" mode)))
  (:method "getOpacity" "()I" () (:public) (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
  (:method "start" "()V" () (:public)
    (when (dex-if-nez (java-field "running")) (java-return))
    (java-set-field "running" 1)
    (java-for-each (c "~ArrayList;" (java-new "~ArrayList;" "(~Collection;)V" (java-field "callbacks"))
                     :as "~Animatable2$AnimationCallback;" :by dex-invoke-virtual)
      (dex-invoke-virtual c "~Animatable2$AnimationCallback;" "onAnimationStart" "(~Drawable;)V" this)))
  (:method "stop" "()V" () (:public)
    (when (not (dex-if-nez (java-field "running"))) (java-return))
    (java-set-field "running" 0)
    (java-for-each (c "~ArrayList;" (java-new "~ArrayList;" "(~Collection;)V" (java-field "callbacks"))
                     :as "~Animatable2$AnimationCallback;" :by dex-invoke-virtual)
      (dex-invoke-virtual c "~Animatable2$AnimationCallback;" "onAnimationEnd" "(~Drawable;)V" this)))
  (:method "reset" "()V" () (:public) (java-set-field "running" 0))
  (:method "reverse" "()V" () (:public))
  (:method "canReverse" "()Z" () (:public) (java-return 0))
  (:get "isRunning" "running")
  (:method "registerAnimationCallback" "(~Animatable2$AnimationCallback;)V" (callback) (:public)
    (when (and
            (dex-if-nez callback)
            (not (dex-if-nez (dex-invoke-virtual (java-field "callbacks") "~ArrayList;" "contains"
                               "(~Object;)Z" callback))))
      (dex-invoke-virtual (java-field "callbacks") "~ArrayList;" "add" "(~Object;)Z" callback)))
  (:method "unregisterAnimationCallback" "(~Animatable2$AnimationCallback;)Z" (callback) (:public)
    (java-return (dex-invoke-virtual (java-field "callbacks") "~ArrayList;" "remove" "(~Object;)Z" callback)))
  (:method "clearAnimationCallbacks" "()V" () (:public)
    (dex-invoke-virtual (java-field "callbacks") "~ArrayList;" "clear" "()V")))
(java-class "~AnimatedVectorDrawable$1;"
  (:super "~Object;" :interfaces ("~Drawable$Callback;") :source t)
  (:field "this$0" "~AnimatedVectorDrawable;" (:final :synthetic))
  (:method "<init>" "(~AnimatedVectorDrawable;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "invalidateDrawable" "(~Drawable;)V" (who) (:public)
    (dex-invoke-virtual (java-field "this$0") "~AnimatedVectorDrawable;" "invalidateSelf" "()V"))
  (:method "scheduleDrawable" "(~Drawable;~Runnable;J)V" (who what when) (:public)
    (dex-invoke-virtual (java-field "this$0") "~AnimatedVectorDrawable;" "scheduleSelf" "(~Runnable;J)V" what
      when))
  (:method "unscheduleDrawable" "(~Drawable;~Runnable;)V" (who what) (:public)
    (dex-invoke-virtual (java-field "this$0") "~AnimatedVectorDrawable;" "unscheduleSelf" "(~Runnable;)V" what)))
(java-class "~AnimationDrawable;"
  (:super "~DrawableContainer;" :interfaces ("~Runnable;" "~Animatable;") :access (:public) :source t)
  (:field "state" "~AnimationDrawable$AnimationState;" (:private :final))
  (:field "frame" "I" (:private))
  (:fields "Z" (:private) "running" "animating")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~AnimationDrawable$AnimationState;~Resources;)V" 0 0))
  (:method "<init>" "(~AnimationDrawable$AnimationState;~Resources;)V" (orig res) (:private :constructor)
    (dex-invoke-direct this "~DrawableContainer;" "<init>" "()V")
    (java-set-field "frame" -1)
    (java-set-field "state" (java-new "~AnimationDrawable$AnimationState;"
                              "(~AnimationDrawable$AnimationState;~AnimationDrawable;~Resources;)V" orig this
                              res))
    (dex-invoke-virtual this :self "setConstantState" "(~DrawableContainer$DrawableContainerState;)V"
      (java-field "state"))
    (when (dex-if-nez orig) (java-self "setFrame" this 0 1 0)))
  (:method "addFrame" "(~Drawable;I)V" (frame duration) (:public)
    (let ((pos (dex-invoke-virtual (java-field "state") "~AnimationDrawable$AnimationState;" "addChild"
                 "(~Drawable;)I" frame)))
      (when (dex-if-ge pos (dex-array-length (dex-iget-object (java-field "state")
                                               "~AnimationDrawable$AnimationState;" "durations" "[I")))
        (let* ((%object-1 (java-field "state")))
          (dex-iput-object %object-1 "~AnimationDrawable$AnimationState;" "durations" "[I"
            (dex-invoke-static "~Arrays;" "copyOf" "([II)[I"
              (dex-iget-object (java-field "state") "~AnimationDrawable$AnimationState;" "durations" "[I")
              (dex-invoke-virtual (java-field "state") "~AnimationDrawable$AnimationState;" "getCapacity"
                "()I")))))
      (let* ((%array-2 (dex-iget-object (java-field "state") "~AnimationDrawable$AnimationState;" "durations"
                         "[I"))
             (%index-3 pos))
        (dex-aput %array-2 %index-3 duration))
      (when (dex-if-ltz (java-field "frame")) (java-self "setFrame" this 0 1 0))))
  (:method "getNumberOfFrames" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "state") "~AnimationDrawable$AnimationState;" "getChildCount"
                   "()I")))
  (:method "getFrame" "(I)~Drawable;" (index) (:public)
    (java-return (dex-invoke-virtual (java-field "state") "~AnimationDrawable$AnimationState;" "getChild"
                   "(I)~Drawable;" index)))
  (:method "getDuration" "(I)I" (i) (:public)
    (java-return (dex-aget
                   (dex-iget-object (java-field "state") "~AnimationDrawable$AnimationState;" "durations" "[I")
                   i)))
  (:method "isOneShot" "()Z" () (:public)
    (java-return (dex-iget-boolean (java-field "state") "~AnimationDrawable$AnimationState;" "oneShot" "Z")))
  (:method "setOneShot" "(Z)V" (one-shot) (:public)
    (let* ((%object-1 (java-field "state")))
      (dex-iput-boolean %object-1 "~AnimationDrawable$AnimationState;" "oneShot" "Z" one-shot)))
  (:method "setVisible" "(ZZ)Z" (visible restart) (:public)
    (let ((changed (dex-invoke-super this "~DrawableContainer;" "setVisible" "(ZZ)Z" visible restart)))
      (if (dex-if-nez visible)
        (when (or (dex-if-nez restart) (dex-if-nez changed))
          (java-self "setFrame" this
            (if (or
                  (or
                    (dex-if-nez restart)
                    (and
                      (not (dex-if-nez (java-field "running")))
                      (not (dex-if-nez (dex-iget-boolean (java-field "state")
                                         "~AnimationDrawable$AnimationState;" "oneShot" "Z")))))
                  (dex-if-ge (java-field "frame") (java-self "getNumberOfFrames" this)))
              0
              (java-field "frame")) 1 (java-field "animating")))
        (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" this))
      (java-return changed)))
  (:method "start" "()V" () (:public)
    (java-set-field "animating" 1)
    (when (not (dex-if-nez (java-field "running")))
      (java-self "setFrame" this 0 0
        (b2i (or
               (dex-if-gt (java-self "getNumberOfFrames" this) 1)
               (not (dex-if-nez (dex-iget-boolean (java-field "state") "~AnimationDrawable$AnimationState;"
                                  "oneShot" "Z"))))))))
  (:method "stop" "()V" () (:public)
    (java-set-field "animating" 0)
    (when (dex-if-nez (java-field "running"))
      (progn
        (java-set-field "frame" -1)
        (java-set-field "running" 0)
        (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" this))))
  (:get "isRunning" "running")
  (:method "run" "()V" () (:public)
    (let ((next (dex-add-int (java-field "frame") 1)))
      (let ((n (java-self "getNumberOfFrames" this)))
        (let ((last (b2i (and
                           (dex-if-nez (dex-iget-boolean (java-field "state")
                                         "~AnimationDrawable$AnimationState;" "oneShot" "Z"))
                           (dex-if-ge next (dex-sub-int n 1))))))
          (when (and
                  (not (dex-if-nez (dex-iget-boolean (java-field "state") "~AnimationDrawable$AnimationState;"
                                     "oneShot" "Z")))
                  (dex-if-ge next n))
            (setq next 0))
          (java-self "setFrame" this next 0 (b2i (not (dex-if-nez last))))))))
  (:method "setFrame" "(IZZ)V" (f unschedule animate) (:private)
    (when (dex-if-ge f (java-self "getNumberOfFrames" this)) (java-return))
    (java-set-field "animating" animate)
    (java-set-field "frame" f)
    (dex-invoke-virtual this :self "selectDrawable" "(I)Z" f)
    (when (or (dex-if-nez unschedule) (dex-if-nez animate))
      (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" this))
    (java-set-field "running" animate)
    (when (dex-if-nez animate)
      (dex-invoke-virtual this :self "scheduleSelf" "(~Runnable;J)V" this
        (dex-add-long (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")
          (dex-int-to-long (dex-aget
                             (dex-iget-object (java-field "state") "~AnimationDrawable$AnimationState;"
                               "durations" "[I") f)))))))
(java-class "~AnimationDrawable$AnimationState;"
  (:super "~DrawableContainer$DrawableContainerState;" :access (:static :final) :source t
    :outer "~AnimationDrawable;")
  (:field "durations" "[I")
  (:field "oneShot" "Z")
  (:method "<init>" "(~AnimationDrawable$AnimationState;~AnimationDrawable;~Resources;)V" (orig owner res)
      (:constructor)
    (dex-invoke-direct this "~DrawableContainer$DrawableContainerState;" "<init>"
      "(~DrawableContainer$DrawableContainerState;~DrawableContainer;~Resources;)V" orig owner res)
    (java-set-field "durations"
      (if (dex-if-nez orig)
        (dex-check-cast "[I" (dex-invoke-virtual (dex-iget-object orig :self "durations" "[I") "[I" "clone"
                               "()~Object;"))
        (dex-new-array "[I" (dex-invoke-virtual this :self "getCapacity" "()I"))))
    (java-set-field "oneShot"
      (b2i (and (dex-if-nez orig) (dex-if-nez (dex-iget-boolean orig :self "oneShot" "Z"))))))
  (:method "newDrawable" "()~Drawable;" () (:public)
    (java-return (java-new "~AnimationDrawable;" "(~AnimationDrawable$AnimationState;~Resources;)V" this 0)))
  (:method "newDrawable" "(~Resources;)~Drawable;" (res) (:public)
    (java-return (java-new "~AnimationDrawable;" "(~AnimationDrawable$AnimationState;~Resources;)V" this res))))
(java-class "~BitmapDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:field "bitmap" "~Bitmap;" (:private))
  (:field "paint" "~Paint;" (:private :final))
  (:field "gravity" "I" (:private))
  (:fields "~Shader$TileMode;" (:private) "tileX" "tileY")
  (:field "dst" "~Rect;" (:private :final))
  (:field "BITMAP_ATTRS" "[I" (:private :static :final))
  (:method "<init>" "(~Resources;~Bitmap;)V" (res bitmap) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I")))
    (java-set-field "gravity" (dex-sget "~Gravity;" "FILL" "I"))
    (java-set-field "dst" (java-new "~Rect;" "()V"))
    (java-set-field "bitmap" bitmap))
  (:method "<init>" "(~Bitmap;)V" (bitmap) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I")))
    (java-set-field "gravity" (dex-sget "~Gravity;" "FILL" "I"))
    (java-set-field "dst" (java-new "~Rect;" "()V"))
    (java-set-field "bitmap" bitmap))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I")))
    (java-set-field "gravity" (dex-sget "~Gravity;" "FILL" "I"))
    (java-set-field "dst" (java-new "~Rect;" "()V")))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    :form
    (let ((b 0))
      (block method
        (dex-invoke-super this "~Drawable;" "inflate"
          "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
        (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
                   "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                   (java-sget "BITMAP_ATTRS"))))
          (dex-try
            (let ((src (dex-invoke-virtual a "~TypedArray;" "getResourceId" "(II)I" 0 0)))
              (when (dex-if-eqz src)
                (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                             (java-string
                               ("~String;" (dex-invoke-interface parser "~XmlPullParser;"
                                             "getPositionDescription" "()~String;"))
                               ": <bitmap> requires a valid 'src' attribute"))))
              (when (java-instance b
                      :self (dex-invoke-virtual r "~Resources;" "getDrawable" "(I~Resources$Theme;)~Drawable;"
                              src theme))
                (java-set-field "bitmap" (dex-iget-object b :self "bitmap" "~Bitmap;")))
              (java-set-field "gravity"
                (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 1 (dex-sget "~Gravity;" "FILL" "I")))
              (let ((mode (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 2 -1)))
                (when (dex-if-gez mode)
                  (let ((t% (dex-aget-object
                              (dex-invoke-static "~Shader$TileMode;" "values" "()[~Shader$TileMode;") mode)))
                    (java-self "setTileModeXY" this t% t%)))))
            (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
          (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)))))
  (:get "getBitmap" "bitmap" (:public :final))
  (:get "getPaint" "paint" (:public :final))
  (:get "getGravity" "gravity")
  (:method "setGravity" "(I)V" (gravity) (:public)
    (java-set-field "gravity" gravity)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getTileModeX" "tileX")
  (:get "getTileModeY" "tileY")
  (:method "setTileModeX" "(~Shader$TileMode;)V" (mode) (:public)
    (java-self "setTileModeXY" this mode (java-field "tileY")))
  (:method "setTileModeY" "(~Shader$TileMode;)V" (mode) (:public :final)
    (java-self "setTileModeXY" this (java-field "tileX") mode))
  (:method "setTileModeXY" "(~Shader$TileMode;~Shader$TileMode;)V" (xmode ymode) (:public)
    (java-set-field "tileX" xmode)
    (java-set-field "tileY" ymode)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setShader" "(~Shader;)~Shader;"
      (if (and (dex-if-nez (java-field "bitmap")) (or (dex-if-nez xmode) (dex-if-nez ymode)))
        (java-new "~BitmapShader;" "(~Bitmap;~Shader$TileMode;~Shader$TileMode;)V" (java-field "bitmap")
          (if (dex-if-nez xmode) xmode (dex-sget-object "~Shader$TileMode;" "CLAMP" "~Shader$TileMode;"))
          (if (dex-if-nez ymode) ymode (dex-sget-object "~Shader$TileMode;" "CLAMP" "~Shader$TileMode;")))
        0))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (when (dex-if-eqz (java-field "bitmap")) (java-return))
    (let ((bounds (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (when (dex-if-nez (dex-invoke-virtual (java-field "paint") "~Paint;" "getShader" "()~Shader;"))
        (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
          (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
            (dex-int-to-float (dex-iget bounds "~Rect;" "left" "I"))
            (dex-int-to-float (dex-iget bounds "~Rect;" "top" "I")))
          (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(FFFF~Paint;)V" (dex-int-to-float 0)
            (dex-int-to-float 0) (dex-int-to-float (dex-invoke-virtual bounds "~Rect;" "width" "()I"))
            (dex-int-to-float (dex-invoke-virtual bounds "~Rect;" "height" "()I")) (java-field "paint"))
          (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save)
          (java-return)))
      (dex-invoke-static "~Gravity;" "apply" "(III~Rect;~Rect;I)V" (java-field "gravity")
        (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "getWidth" "()I")
        (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "getHeight" "()I") bounds (java-field "dst")
        (dex-invoke-virtual this :self "getLayoutDirection" "()I"))
      (dex-invoke-virtual canvas "~Canvas;" "drawBitmap" "(~Bitmap;~Rect;~Rect;~Paint;)V"
        (java-field "bitmap") 0 (java-field "dst") (java-field "paint"))))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setAlpha" "(I)V" alpha)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:delegate "getAlpha" "()I" () "paint")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
      color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "getOpacity" "()I" () (:public)
    (java-return (if (and
                       (and
                         (dex-if-nez (java-field "bitmap"))
                         (not (dex-if-nez (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "hasAlpha"
                                            "()Z"))))
                       (dex-if-ge (dex-invoke-virtual (java-field "paint") "~Paint;" "getAlpha" "()I") 255))
                   (dex-sget "~PixelFormat;" "OPAQUE" "I")
                   (dex-sget "~PixelFormat;" "TRANSLUCENT" "I"))))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "bitmap"))
                   (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "getWidth" "()I")
                   -1)))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "bitmap"))
                   (dex-invoke-virtual (java-field "bitmap") "~Bitmap;" "getHeight" "()I")
                   -1)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "BITMAP_ATTRS" (java-array "[I" 16843033 16842927 16843265))))
(java-class "~ClipDrawable;"
  (:super "~DrawableWrapper;" :access (:public) :source t)
  (:consts ("HORIZONTAL" 1) ("VERTICAL" 2))
  (:field "MAX_LEVEL" "I" (:private :static :final) 10000)
  (:fields "I" (:private :final) "gravity" "orientation")
  (:field "tmp" "~Rect;" (:private :final))
  (:method "<init>" "(~Drawable;II)V" (drawable gravity orientation) (:public :constructor)
    (dex-invoke-direct this "~DrawableWrapper;" "<init>" "(~Drawable;)V" drawable)
    (java-set-field "tmp" (java-new "~Rect;" "()V"))
    (java-set-field "gravity" gravity)
    (java-set-field "orientation" orientation))
  (:method "onLevelChange" "(I)Z" (level) (:protected)
    (dex-invoke-super this "~DrawableWrapper;" "onLevelChange" "(I)Z" level)
    (dex-invoke-virtual this :self "invalidateSelf" "()V")
    (java-return 1))
  (:method "getOpacity" "()I" () (:public)
    (let ((dr (dex-invoke-virtual this :self "getDrawable" "()~Drawable;")))
      (when (or
              (or
                (dex-if-eqz dr)
                (dex-if-eq (dex-invoke-virtual dr "~Drawable;" "getOpacity" "()I")
                  (dex-sget "~PixelFormat;" "TRANSPARENT" "I")))
              (dex-if-eqz (dex-invoke-virtual this :self "getLevel" "()I")))
        (java-return (dex-sget "~PixelFormat;" "TRANSPARENT" "I")))
      (java-return (if (dex-if-ge (dex-invoke-virtual this :self "getLevel" "()I") (java-sget "MAX_LEVEL"))
                     (dex-invoke-virtual dr "~Drawable;" "getOpacity" "()I")
                     (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((dr (dex-invoke-virtual this :self "getDrawable" "()~Drawable;")))
      (let ((level (dex-invoke-virtual this :self "getLevel" "()I")))
        (when (or (dex-if-eqz dr) (dex-if-eqz level)) (java-return))
        (let ((bounds (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
          (let ((w (dex-invoke-virtual bounds "~Rect;" "width" "()I")))
            (let ((h (dex-invoke-virtual bounds "~Rect;" "height" "()I")))
              (when (dex-if-nez (dex-and-int (java-field "orientation") (java-sget "HORIZONTAL")))
                (setq w (dex-long-to-int (dex-div-long
                                           (dex-mul-long (dex-int-to-long w) (dex-int-to-long level))
                                           (dex-int-to-long (java-sget "MAX_LEVEL"))))))
              (when (dex-if-nez (dex-and-int (java-field "orientation") (java-sget "VERTICAL")))
                (setq h (dex-long-to-int (dex-div-long
                                           (dex-mul-long (dex-int-to-long h) (dex-int-to-long level))
                                           (dex-int-to-long (java-sget "MAX_LEVEL"))))))
              (dex-invoke-static "~Gravity;" "apply" "(III~Rect;~Rect;I)V" (java-field "gravity") w h bounds
                (java-field "tmp") (dex-invoke-virtual this :self "getLayoutDirection" "()I"))
              (when (and (dex-if-gtz w) (dex-if-gtz h))
                (progn
                  (dex-invoke-virtual canvas "~Canvas;" "save" "()I")
                  (dex-invoke-virtual canvas "~Canvas;" "clipRect" "(~Rect;)Z" (java-field "tmp"))
                  (dex-invoke-virtual dr "~Drawable;" "draw" "(~Canvas;)V" canvas)
                  (dex-invoke-virtual canvas "~Canvas;" "restore" "()V"))))))))))
(java-class "~ColorDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:fields "I" (:private) "baseColor" "useColor")
  (:field "filter" "~ColorFilter;" (:private))
  (:field "paint" "~Paint;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I"))))
  (:method "<init>" "(I)V" (color) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-self "setColor" this color))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (when (or (dex-if-nez (dex-ushr-int (java-field "useColor") 24)) (dex-if-nez (java-field "filter")))
      (progn
        (dex-invoke-virtual (java-field "paint") "~Paint;" "setColor" "(I)V" (java-field "useColor"))
        (dex-invoke-virtual (java-field "paint") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
          (java-field "filter"))
        (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(~Rect;~Paint;)V"
          (dex-invoke-virtual this :self "getBounds" "()~Rect;") (java-field "paint")))))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~Drawable;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-array "[I" 16843173))))
      (dex-try
        (java-self "setColor" this
          (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 0 (java-field "baseColor")))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))))
  (:get "getColor" "useColor")
  (:method "setColor" "(I)V" (color) (:public)
    (when (or (dex-if-ne (java-field "baseColor") color) (dex-if-ne (java-field "useColor") color))
      (progn
        (java-set-field "baseColor" (let ((%value-1 color)) (java-set-field "useColor" %value-1) %value-1))
        (dex-invoke-virtual this :self "invalidateSelf" "()V"))))
  (:method "getAlpha" "()I" () (:public) (java-return (dex-ushr-int (java-field "useColor") 24)))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (let ((base (dex-ushr-int (java-field "baseColor") 24)))
      (java-set-field "useColor"
        (dex-or-int (dex-and-int (java-field "baseColor") 16777215)
          (dex-shl-int (dex-shr-int (dex-mul-int base (dex-add-int alpha (dex-shr-int alpha 7))) 8) 24)))
      (dex-invoke-virtual this :self "invalidateSelf" "()V")))
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-set-field "filter" color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getColorFilter" "filter")
  (:method "getOpacity" "()I" () (:public)
    (let ((a (dex-ushr-int (java-field "useColor") 24)))
      (java-return (if (dex-if-eq a 255)
                     (dex-sget "~PixelFormat;" "OPAQUE" "I")
                     (if (dex-if-eqz a)
                       (dex-sget "~PixelFormat;" "TRANSPARENT" "I")
                       (dex-sget "~PixelFormat;" "TRANSLUCENT" "I"))))))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (dex-invoke-virtual outline "~Outline;" "setRect" "(~Rect;)V"
      (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
    (dex-invoke-virtual outline "~Outline;" "setAlpha" "(F)V"
      (dex-div-float (dex-int-to-float (dex-ushr-int (java-field "useColor") 24)) (dex-const-float #x437F0000))))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public)
    (let ((color (java-field "baseColor")))
      (java-return (java-new "~ColorDrawable$1;" "(~ColorDrawable;I)V" this color)))))
(java-class "~ColorDrawable$1;"
  (:super "~Drawable$ConstantState;" :source t)
  (:field "this$0" "~ColorDrawable;" (:final :synthetic))
  (:field "val$color" "I" (:final :synthetic))
  (:method "<init>" "(~ColorDrawable;I)V" (%outer color) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$color" color)
    (dex-invoke-direct this "~Drawable$ConstantState;" "<init>" "()V"))
  (:method "newDrawable" "()~Drawable;" () (:public)
    (java-return (java-new "~ColorDrawable;" "(I)V" (java-field "val$color"))))
  (:method "getChangingConfigurations" "()I" () (:public) (java-return 0)))
(java-class "~ColorStateListDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:field "colors" "~ColorStateList;" (:private))
  (:field "alpha" "I" (:private))
  (:field "filter" "~ColorFilter;" (:private))
  (:field "paint" "~Paint;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~ColorStateList;)V"
      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" 0)))
  (:method "<init>" "(~ColorStateList;)V" (color-state-list) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "alpha" 255)
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "colors" color-state-list))
  (:method "color" "()I" () (:private)
    (let ((c (dex-invoke-virtual (java-field "colors") "~ColorStateList;" "getColorForState" "([II)I"
               (dex-invoke-virtual this :self "getState" "()[I")
               (dex-invoke-virtual (java-field "colors") "~ColorStateList;" "getDefaultColor" "()I"))))
      (java-return (dex-or-int (dex-and-int c 16777215)
                     (dex-shl-int
                       (dex-shr-int
                         (dex-mul-int (dex-ushr-int c 24)
                           (dex-add-int (java-field "alpha") (dex-shr-int (java-field "alpha") 7))) 8) 24)))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((c (java-self "color" this)))
      (when (or (dex-if-nez (dex-ushr-int c 24)) (dex-if-nez (java-field "filter")))
        (progn
          (dex-invoke-virtual (java-field "paint") "~Paint;" "setColor" "(I)V" c)
          (dex-invoke-virtual (java-field "paint") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
            (java-field "filter"))
          (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(~Rect;~Paint;)V"
            (dex-invoke-virtual this :self "getBounds" "()~Rect;") (java-field "paint"))))))
  (:get "getColorStateList" "colors")
  (:method "setColorStateList" "(~ColorStateList;)V" (color-state-list) (:public)
    (java-set-field "colors" color-state-list)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:delegate "isStateful" "()Z" () "colors")
  (:method "hasFocusStateSpecified" "()Z" () (:public)
    (java-return (dex-invoke-virtual (java-field "colors") "~ColorStateList;" "isStateful" "()Z")))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (dex-invoke-virtual this :self "invalidateSelf" "()V")
    (java-return (dex-invoke-virtual (java-field "colors") "~ColorStateList;" "isStateful" "()Z")))
  (:get "getAlpha" "alpha")
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (java-set-field "alpha" alpha)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "clearAlpha" "()V" () (:public) (java-self "setAlpha" this 255))
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-set-field "filter" color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getColorFilter" "filter")
  (:method "getOpacity" "()I" () (:public)
    (let ((a (dex-ushr-int (java-self "color" this) 24)))
      (java-return (if (dex-if-eq a 255)
                     (dex-sget "~PixelFormat;" "OPAQUE" "I")
                     (if (dex-if-eqz a)
                       (dex-sget "~PixelFormat;" "TRANSPARENT" "I")
                       (dex-sget "~PixelFormat;" "TRANSLUCENT" "I"))))))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (dex-invoke-virtual outline "~Outline;" "setRect" "(~Rect;)V"
      (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
    (dex-invoke-virtual outline "~Outline;" "setAlpha" "(F)V"
      (dex-div-float (dex-int-to-float (dex-ushr-int (java-self "color" this) 24))
        (dex-const-float #x437F0000))))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public)
    (let ((list (java-field "colors")))
      (java-return (java-new "~ColorStateListDrawable$1;" "(~ColorStateListDrawable;~ColorStateList;)V" this
                     list)))))
(java-class "~ColorStateListDrawable$1;"
  (:super "~Drawable$ConstantState;" :source t)
  (:field "this$0" "~ColorStateListDrawable;" (:final :synthetic))
  (:field "val$list" "~ColorStateList;" (:final :synthetic))
  (:method "<init>" "(~ColorStateListDrawable;~ColorStateList;)V" (%outer list) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$list" list)
    (dex-invoke-direct this "~Drawable$ConstantState;" "<init>" "()V"))
  (:method "newDrawable" "()~Drawable;" () (:public)
    (java-return (java-new "~ColorStateListDrawable;" "(~ColorStateList;)V" (java-field "val$list"))))
  (:method "getChangingConfigurations" "()I" () (:public) (java-return 0)))
(java-class "~Drawable;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "ZERO_BOUNDS" "~Rect;" (:private :static :final))
  (:field "bounds" "~Rect;" (:private))
  (:field "stateSet" "[I" (:private))
  (:fields "I" (:private) "level" "changingConfigurations")
  (:field "callback" "~WeakReference;" (:private))
  (:field "visible" "Z" (:private))
  (:field "layoutDirection" "I" (:private))
  (:field "sourceRes" "~Resources;" (:private))
  (:field "sourceId" "I" (:private))
  (:field "sourceTheme" "~Resources$Theme;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bounds" (java-sget "ZERO_BOUNDS"))
    (java-set-field "stateSet" (dex-sget-object "~StateSet;" "WILD_CARD" "[I"))
    (java-set-field "visible" 1))
  (:method "load" "(~Resources;I~Resources$Theme;)~Drawable;" (res id theme) (:public :static)
    (let ((d (java-static "loadResource" res id theme)))
      (when (and (dex-if-nez d) (dex-if-eqz (dex-iget-object d :self "sourceRes" "~Resources;")))
        (progn
          (dex-iput-object d :self "sourceRes" "~Resources;" res)
          (dex-iput d :self "sourceId" "I" id)
          (dex-iput-object d :self "sourceTheme" "~Resources$Theme;" theme)))
      (java-return d)))
  (:method "loadResource" "(~Resources;I~Resources$Theme;)~Drawable;" (res id theme) (:private :static)
    (let ((v (java-new "~TypedValue;" "()V")))
      (dex-invoke-virtual res "~Resources;" "getValue" "(I~TypedValue;Z)V" id v 1)
      (when (and
              (dex-if-ge (dex-iget v "~TypedValue;" "type" "I")
                (dex-sget "~TypedValue;" "TYPE_FIRST_COLOR_INT" "I"))
              (dex-if-le (dex-iget v "~TypedValue;" "type" "I")
                (dex-sget "~TypedValue;" "TYPE_LAST_COLOR_INT" "I")))
        (java-return (java-new "~ColorDrawable;" "(I)V" (dex-iget v "~TypedValue;" "data" "I"))))
      (let ((file (if (and
                        (dex-if-eq (dex-iget v "~TypedValue;" "type" "I")
                          (dex-sget "~TypedValue;" "TYPE_STRING" "I"))
                        (dex-if-nez (dex-iget-object v "~TypedValue;" "string" "~CharSequence;")))
                    (dex-invoke-interface (dex-iget-object v "~TypedValue;" "string" "~CharSequence;")
                      "~CharSequence;" "toString" "()~String;")
                    0)))
        (when (dex-if-eqz file)
          (dex-throw (java-new "~Resources$NotFoundException;" "(~String;)V"
                       (java-string "Resource ID #0x"
                         ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))
                         " is not a drawable (type 0x"
                         ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;"
                                       (dex-iget v "~TypedValue;" "type" "I"))) ")"))))
        (when (dex-if-nez (dex-invoke-virtual file "~String;" "endsWith" "(~String;)Z"
                            (dex-const-string ".xml")))
          (dex-try-with ((parser (dex-invoke-virtual res "~Resources;" "getXml" "(I)~XmlResourceParser;" id)))
            (java-return (dex-invoke-static :self "createFromXml"
                           "(~Resources;~XmlPullParser;~Resources$Theme;)~Drawable;" res parser theme))
            (:catch ("~XmlPullParserException;" "~IOException;") e
              (dex-throw (java-new "~Resources$NotFoundException;" "(~String;~Exception;)V"
                           (java-string "File " ("~String;" file) " from drawable resource ID #0x"
                             ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))) e)))))
        (dex-try-with ((is (dex-invoke-virtual res "~Resources;" "openRawResource" "(I)~InputStream;" id)))
          (let ((d (dex-invoke-static :self "createFromResourceStream"
                     "(~Resources;~TypedValue;~InputStream;~String;~BitmapFactory$Options;)~Drawable;" res v
                     is file 0)))
            (when (dex-if-eqz d)
              (dex-throw (java-new "~Resources$NotFoundException;" "(~String;)V"
                           (java-string "File " ("~String;" file) " from drawable resource ID #0x"
                             ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))
                             " does not decode"))))
            (java-return d))
          (:catch ("~IOException;") e-2
            (dex-throw (java-new "~Resources$NotFoundException;" "(~String;~Exception;)V"
                         (java-string "File " ("~String;" file) " from drawable resource ID #0x"
                           ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))) e-2)))))))
  (:method "createFromXml" "(~Resources;~XmlPullParser;)~Drawable;" (r parser) (:public :static)
    (java-return (dex-invoke-static :self "createFromXml"
                   "(~Resources;~XmlPullParser;~Resources$Theme;)~Drawable;" r parser 0)))
  (:method "createFromXml" "(~Resources;~XmlPullParser;~Resources$Theme;)~Drawable;" (r parser theme)
      (:public :static)
    (let ((type 0))
      (java-loop ((and
                    (dex-if-ne (setq type (dex-invoke-interface parser "~XmlPullParser;" "next" "()I"))
                      (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                    (dex-if-ne type (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))))
      (when (dex-if-ne type (dex-sget "~XmlPullParser;" "START_TAG" "I"))
        (dex-throw (java-new "~XmlPullParserException;" "(~String;)V" (dex-const-string "No start tag found"))))
      (java-return (dex-invoke-static :self "createFromXmlInner"
                     "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)~Drawable;" r parser
                     (dex-invoke-static "~Xml;" "asAttributeSet" "(~XmlPullParser;)~AttributeSet;" parser)
                     theme))))
  (:method "createFromResourceStream" "(~Resources;~TypedValue;~InputStream;~String;)~Drawable;"
      (res value is src-name) (:public :static)
    (java-return (dex-invoke-static :self "createFromResourceStream"
                   "(~Resources;~TypedValue;~InputStream;~String;~BitmapFactory$Options;)~Drawable;" res value
                   is src-name 0)))
  (:method "createFromResourceStream"
      "(~Resources;~TypedValue;~InputStream;~String;~BitmapFactory$Options;)~Drawable;"
      (res value is src-name opts) (:public :static)
    (when (dex-if-eqz is) (java-return 0))
    (let ((pad (java-new "~Rect;" "()V")))
      (when (dex-if-eqz opts) (setq opts (java-new "~BitmapFactory$Options;" "()V")))
      (let ((bm (dex-invoke-static "~BitmapFactory;" "decodeResourceStream"
                  "(~Resources;~TypedValue;~InputStream;~Rect;~BitmapFactory$Options;)~Bitmap;" res value is
                  pad opts)))
        (when (dex-if-eqz bm) (java-return 0))
        (let ((chunk (dex-invoke-virtual bm "~Bitmap;" "getNinePatchChunk" "()[B")))
          (when (and
                  (dex-if-nez chunk)
                  (dex-if-nez (dex-invoke-static "~NinePatch;" "isNinePatchChunk" "([B)Z" chunk)))
            (java-return (java-new "~NinePatchDrawable;" "(~Resources;~Bitmap;[B~Rect;~String;)V" res bm chunk
                           pad src-name)))
          (java-return (java-new "~BitmapDrawable;" "(~Resources;~Bitmap;)V" res bm))))))
  (:method "createFromStream" "(~InputStream;~String;)~Drawable;" (is src-name) (:public :static)
    (java-return (dex-invoke-static :self "createFromResourceStream"
                   "(~Resources;~TypedValue;~InputStream;~String;)~Drawable;" 0 0 is src-name)))
  (:method "createFromPath" "(~String;)~Drawable;" (path-name) (:public :static)
    (when (dex-if-eqz path-name) (java-return 0))
    (dex-try-with ((is (java-new "~FileInputStream;" "(~String;)V" path-name)))
      (java-return (dex-invoke-static :self "createFromResourceStream"
                     "(~Resources;~TypedValue;~InputStream;~String;)~Drawable;" 0 0 is path-name))
      (:catch ("~IOException;") e (java-return 0))))
  (:method "createFromXmlInner" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)~Drawable;"
      (r parser attrs theme) (:public :static)
    (let ((d 0))
      (block break-1
        (let ((%switch-2 (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;")))
          (tagbody
            (dex-string-switch %switch-2 (("selector") case-3) (("animated-selector") case-4)
              (("animation-list") case-5) (("layer-list") case-6) (("ripple") case-7) (("shape") case-8)
              (("inset") case-9) (("rotate") case-10) (("vector") case-11) (("animated-vector") case-12)
              (("adaptive-icon") case-13) (("color") case-14) (("bitmap") case-15) (("nine-patch") case-16)
              (:default case-17))
            case-3
            (setq d (java-new "~StateListDrawable;" "()V"))
            (return-from break-1)
            case-4
            (setq d (java-new "~AnimatedStateListDrawable;" "()V"))
            (return-from break-1)
            case-5
            (setq d (java-new "~AnimationDrawable;" "()V"))
            (return-from break-1)
            case-6
            (setq d (java-new "~LayerDrawable;" "()V"))
            (return-from break-1)
            case-7
            (setq d (java-new "~RippleDrawable;" "()V"))
            (return-from break-1)
            case-8
            (setq d (java-new "~GradientDrawable;" "()V"))
            (return-from break-1)
            case-9
            (setq d (java-new "~InsetDrawable;" "()V"))
            (return-from break-1)
            case-10
            (setq d (java-new "~RotateDrawable;" "()V"))
            (return-from break-1)
            case-11
            (setq d (java-new "~VectorDrawable;" "()V"))
            (return-from break-1)
            case-12
            (setq d (java-new "~AnimatedVectorDrawable;" "()V"))
            (return-from break-1)
            case-13
            (setq d (java-new "~AdaptiveIconDrawable;" "()V"))
            (return-from break-1)
            case-14
            (setq d (java-new "~ColorDrawable;" "()V"))
            (return-from break-1)
            case-15
            (setq d (java-new "~BitmapDrawable;" "()V"))
            (return-from break-1)
            case-16
            (let ((src (dex-invoke-interface attrs "~AttributeSet;" "getAttributeResourceValue"
                         "(~String;~String;I)I" (dex-sget-object "~DrawableXml;" "ANDROID" "~String;")
                         (dex-const-string "src") 0)))
              (when (dex-if-eqz src)
                (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                             (java-string
                               ("~String;" (dex-invoke-interface parser "~XmlPullParser;"
                                             "getPositionDescription" "()~String;"))
                               ": <nine-patch> requires a valid src attribute"))))
              (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)
              (java-return (dex-invoke-virtual r "~Resources;" "getDrawable" "(I~Resources$Theme;)~Drawable;"
                             src theme)))
            case-17
            (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                         (java-string
                           ("~String;" (dex-invoke-interface parser "~XmlPullParser;" "getPositionDescription"
                                         "()~String;")) ": invalid drawable tag "
                           ("~String;" (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;"))))))))
      (dex-invoke-virtual d :self "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r
        parser attrs theme)
      (java-return d)))
  (:method "createFromXmlInner" "(~Resources;~XmlPullParser;~AttributeSet;)~Drawable;" (r parser attrs)
      (:public :static)
    (java-return (dex-invoke-static :self "createFromXmlInner"
                   "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)~Drawable;" r parser attrs 0)))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;)V" (r parser attrs) (:public)
    (dex-invoke-virtual this :self "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r
      parser attrs 0))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (java-set-field "visible"
      (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
        (dex-const-string "http://schemas.android.com/apk/res/android") (dex-const-string "visible")
        (java-field "visible"))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public :abstract))
  (:method "setBounds" "(IIII)V" (left top right bottom) (:public)
    (let ((old (java-field "bounds")))
      (when (dex-if-eq old (java-sget "ZERO_BOUNDS"))
        (setq old (let ((%value-1 (java-new "~Rect;" "()V"))) (java-set-field "bounds" %value-1) %value-1)))
      (when (or
              (or
                (or
                  (dex-if-ne (dex-iget old "~Rect;" "left" "I") left)
                  (dex-if-ne (dex-iget old "~Rect;" "top" "I") top))
                (dex-if-ne (dex-iget old "~Rect;" "right" "I") right))
              (dex-if-ne (dex-iget old "~Rect;" "bottom" "I") bottom))
        (progn
          (when (not (dex-if-nez (dex-invoke-virtual old "~Rect;" "isEmpty" "()Z")))
            (java-self "invalidateSelf" this))
          (dex-invoke-virtual (java-field "bounds") "~Rect;" "set" "(IIII)V" left top right bottom)
          (java-self "onBoundsChange" this (java-field "bounds"))))))
  (:method "setBounds" "(~Rect;)V" (b) (:public)
    (dex-invoke-virtual this :self "setBounds" "(IIII)V" (dex-iget b "~Rect;" "left" "I")
      (dex-iget b "~Rect;" "top" "I") (dex-iget b "~Rect;" "right" "I") (dex-iget b "~Rect;" "bottom" "I")))
  (:method "copyBounds" "(~Rect;)V" (bounds) (:public :final)
    (dex-invoke-virtual bounds "~Rect;" "set" "(~Rect;)V" (java-field "bounds")))
  (:method "copyBounds" "()~Rect;" () (:public :final)
    (java-return (java-new "~Rect;" "(~Rect;)V" (java-field "bounds"))))
  (:method "getBounds" "()~Rect;" () (:public :final)
    (when (dex-if-eq (java-field "bounds") (java-sget "ZERO_BOUNDS"))
      (java-set-field "bounds" (java-new "~Rect;" "()V")))
    (java-return (java-field "bounds")))
  (:method "getDirtyBounds" "()~Rect;" () (:public) (java-return (java-self "getBounds" this)))
  (:set "setChangingConfigurations" "changingConfigurations" configs)
  (:get "getChangingConfigurations" "changingConfigurations")
  (:method "setDither" "(Z)V" (dither) (:public))
  (:method "setFilterBitmap" "(Z)V" (filter) (:public))
  (:method "isFilterBitmap" "()Z" () (:public) (java-return 0))
  (:method "setCallback" "(~Drawable$Callback;)V" (cb) (:public :final)
    (java-set-field "callback" (if (dex-if-nez cb) (java-new "~WeakReference;" "(~Object;)V" cb) 0)))
  (:method "getCallback" "()~Drawable$Callback;" () (:public)
    (java-return (if (dex-if-nez (java-field "callback"))
                   (dex-check-cast "~Drawable$Callback;"
                     (dex-invoke-virtual (java-field "callback") "~WeakReference;" "get" "()~Object;"))
                   0)))
  (:method "invalidateSelf" "()V" () (:public)
    (let ((cb (java-self "getCallback" this)))
      (when (dex-if-nez cb)
        (dex-invoke-interface cb "~Drawable$Callback;" "invalidateDrawable" "(~Drawable;)V" this))))
  (:method "scheduleSelf" "(~Runnable;J)V" (what when) (:public)
    (let ((cb (java-self "getCallback" this)))
      (when (dex-if-nez cb)
        (dex-invoke-interface cb "~Drawable$Callback;" "scheduleDrawable" "(~Drawable;~Runnable;J)V" this what
          when))))
  (:method "unscheduleSelf" "(~Runnable;)V" (what) (:public)
    (let ((cb (java-self "getCallback" this)))
      (when (dex-if-nez cb)
        (dex-invoke-interface cb "~Drawable$Callback;" "unscheduleDrawable" "(~Drawable;~Runnable;)V" this
          what))))
  (:get "getLayoutDirection" "layoutDirection")
  (:method "setLayoutDirection" "(I)Z" (dir) (:public :final)
    (when (dex-if-eq (java-field "layoutDirection") dir) (java-return 0))
    (java-set-field "layoutDirection" dir)
    (java-return (java-self "onLayoutDirectionChanged" this dir)))
  (:method "onLayoutDirectionChanged" "(I)Z" (layout-direction) (:public) (java-return 0))
  (:method "setAlpha" "(I)V" (alpha) (:public :abstract))
  (:method "getAlpha" "()I" () (:public) (java-return 255))
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public :abstract))
  (:method "setColorFilter" "(I~PorterDuff$Mode;)V" (color mode) (:public)
    (dex-invoke-virtual this :self "setColorFilter" "(~ColorFilter;)V"
      (java-new "~PorterDuffColorFilter;" "(I~PorterDuff$Mode;)V" color mode)))
  (:method "setTint" "(I)V" (tint) (:public)
    (java-self "setTintList" this (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" tint)))
  (:method "setTintList" "(~ColorStateList;)V" (tint) (:public))
  (:method "setTintMode" "(~PorterDuff$Mode;)V" (tint-mode) (:public))
  (:method "setTintBlendMode" "(~BlendMode;)V" (blend-mode) (:public))
  (:method "getColorFilter" "()~ColorFilter;" () (:public) (java-return 0))
  (:method "clearColorFilter" "()V" () (:public)
    (dex-invoke-virtual this :self "setColorFilter" "(~ColorFilter;)V" 0))
  (:method "setHotspot" "(FF)V" (x y) (:public))
  (:method "setHotspotBounds" "(IIII)V" (left top right bottom) (:public))
  (:method "getHotspotBounds" "(~Rect;)V" (out) (:public)
    (dex-invoke-virtual out "~Rect;" "set" "(~Rect;)V" (java-self "getBounds" this)))
  (:method "isProjected" "()Z" () (:public) (java-return 0))
  (:method "isStateful" "()Z" () (:public) (java-return 0))
  (:method "hasFocusStateSpecified" "()Z" () (:public) (java-return 0))
  (:method "setState" "([I)Z" (state-set) (:public)
    (when (not (dex-if-nez (dex-invoke-static "~Arrays;" "equals" "([I[I)Z" (java-field "stateSet") state-set)))
      (progn (java-set-field "stateSet" state-set) (java-return (java-self "onStateChange" this state-set))))
    (java-return 0))
  (:get "getState" "stateSet")
  (:method "jumpToCurrentState" "()V" () (:public))
  (:method "getCurrent" "()~Drawable;" () (:public) (java-return this))
  (:method "setLevel" "(I)Z" (level) (:public :final)
    (when (dex-if-ne (java-field "level") level)
      (progn (java-set-field "level" level) (java-return (java-self "onLevelChange" this level))))
    (java-return 0))
  (:get "getLevel" "level" (:public :final))
  (:method "setVisible" "(ZZ)Z" (visible restart) (:public)
    (let ((changed (b2i (dex-if-ne (java-field "visible") visible))))
      (when (dex-if-nez changed) (progn (java-set-field "visible" visible) (java-self "invalidateSelf" this)))
      (java-return changed)))
  (:get "isVisible" "visible" (:public :final))
  (:method "setAutoMirrored" "(Z)V" (mirrored) (:public))
  (:method "isAutoMirrored" "()Z" () (:public) (java-return 0))
  (:method "applyTheme" "(~Resources$Theme;)V" (t%) (:public))
  (:method "canApplyTheme" "()Z" () (:public) (java-return 0))
  (:method "getOpacity" "()I" () (:public :abstract))
  (:method "resolveOpacity" "(II)I" (op1 op2) (:public :static)
    (when (dex-if-eq op1 op2) (java-return op1))
    (when (or
            (dex-if-eq op1 (dex-sget "~PixelFormat;" "UNKNOWN" "I"))
            (dex-if-eq op2 (dex-sget "~PixelFormat;" "UNKNOWN" "I")))
      (java-return (dex-sget "~PixelFormat;" "UNKNOWN" "I")))
    (when (or
            (dex-if-eq op1 (dex-sget "~PixelFormat;" "TRANSLUCENT" "I"))
            (dex-if-eq op2 (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
      (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
    (when (or
            (dex-if-eq op1 (dex-sget "~PixelFormat;" "TRANSPARENT" "I"))
            (dex-if-eq op2 (dex-sget "~PixelFormat;" "TRANSPARENT" "I")))
      (java-return (dex-sget "~PixelFormat;" "TRANSPARENT" "I")))
    (java-return (dex-sget "~PixelFormat;" "OPAQUE" "I")))
  (:method "getTransparentRegion" "()~Region;" () (:public) (java-return 0))
  (:method "onStateChange" "([I)Z" (state) (:protected) (java-return 0))
  (:method "onLevelChange" "(I)Z" (level) (:protected) (java-return 0))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected))
  (:method "getIntrinsicWidth" "()I" () (:public) (java-return -1))
  (:method "getIntrinsicHeight" "()I" () (:public) (java-return -1))
  (:method "getMinimumWidth" "()I" () (:public)
    (let ((w (java-self "getIntrinsicWidth" this)))
      (java-return (dex-invoke-static "~Math;" "max" "(II)I" w 0))))
  (:method "getMinimumHeight" "()I" () (:public)
    (let ((h (java-self "getIntrinsicHeight" this)))
      (java-return (dex-invoke-static "~Math;" "max" "(II)I" h 0))))
  (:method "getPadding" "(~Rect;)Z" (padding) (:public)
    (dex-invoke-virtual padding "~Rect;" "set" "(IIII)V" 0 0 0 0)
    (java-return 0))
  (:method "getOpticalInsets" "()~Insets;" () (:public)
    (java-return (dex-sget-object "~Insets;" "NONE" "~Insets;")))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (dex-invoke-virtual outline "~Outline;" "setRect" "(~Rect;)V" (java-self "getBounds" this))
    (dex-invoke-virtual outline "~Outline;" "setAlpha" "(F)V" (dex-int-to-float 0)))
  (:method "mutate" "()~Drawable;" () (:public) (java-return this))
  (:method "fromResource" "()Z" () (:final) (java-return (b2i (dex-if-nez (java-field "sourceRes")))))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public)
    (when (dex-if-eqz (java-field "sourceRes")) (java-return 0))
    (let ((r (java-field "sourceRes")))
      (let ((id (java-field "sourceId")))
        (let ((t% (java-field "sourceTheme")))
          (java-return (java-new "~Drawable$1;" "(~Drawable;~Resources;I~Resources$Theme;)V" this r id t%))))))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "ZERO_BOUNDS" (java-new "~Rect;" "()V"))))
(java-class "~Drawable$Callback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Drawable;")
  (:method "invalidateDrawable" "(~Drawable;)V" (who) (:public :abstract))
  (:method "scheduleDrawable" "(~Drawable;~Runnable;J)V" (who what when) (:public :abstract))
  (:method "unscheduleDrawable" "(~Drawable;~Runnable;)V" (who what) (:public :abstract)))
(java-class "~Drawable$ConstantState;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~Drawable;")
  (:super-init "()V" ())
  (:method "newDrawable" "()~Drawable;" () (:public :abstract))
  (:method "newDrawable" "(~Resources;)~Drawable;" (res) (:public)
    (java-return (dex-invoke-virtual this :self "newDrawable" "()~Drawable;")))
  (:method "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" (res theme) (:public)
    (java-return (dex-invoke-virtual this :self "newDrawable" "(~Resources;)~Drawable;" res)))
  (:method "getChangingConfigurations" "()I" () (:public :abstract))
  (:method "canApplyTheme" "()Z" () (:public) (java-return 0)))
(java-class "~Drawable$Copy;"
  (:super "~Drawable$ConstantState;" :access (:static :abstract) :source t :outer "~Drawable;")
  (:super-init "()V" () (:constructor))
  (:method "newDrawable" "()~Drawable;" () (:public)
    (java-return (dex-invoke-virtual this :self "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" 0 0)))
  (:method "newDrawable" "(~Resources;)~Drawable;" (res) (:public)
    (java-return (dex-invoke-virtual this :self "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" res 0)))
  (:method "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" (res theme) (:public :abstract))
  (:method "getChangingConfigurations" "()I" () (:public) (java-return 0)))
(java-class "~Drawable$1;"
  (:super "~Drawable$ConstantState;" :source t)
  (:field "this$0" "~Drawable;" (:final :synthetic))
  (:field "val$r" "~Resources;" (:final :synthetic))
  (:field "val$id" "I" (:final :synthetic))
  (:field "val$t" "~Resources$Theme;" (:final :synthetic))
  (:method "<init>" "(~Drawable;~Resources;I~Resources$Theme;)V" (%outer r id t%) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$r" r)
    (java-set-field "val$id" id)
    (java-set-field "val$t" t%)
    (dex-invoke-direct this "~Drawable$ConstantState;" "<init>" "()V"))
  (:method "newDrawable" "()~Drawable;" () (:public)
    (java-return (dex-invoke-virtual (java-field "val$r") "~Resources;" "getDrawable"
                   "(I~Resources$Theme;)~Drawable;" (java-field "val$id") (java-field "val$t"))))
  (:method "newDrawable" "(~Resources;)~Drawable;" (res) (:public)
    (java-return (dex-invoke-virtual (if (dex-if-nez res) res (java-field "val$r")) "~Resources;"
                   "getDrawable" "(I~Resources$Theme;)~Drawable;" (java-field "val$id") (java-field "val$t"))))
  (:method "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" (res theme) (:public)
    (java-return (dex-invoke-virtual (if (dex-if-nez res) res (java-field "val$r")) "~Resources;"
                   "getDrawable" "(I~Resources$Theme;)~Drawable;" (java-field "val$id")
                   (if (dex-if-nez theme) theme (java-field "val$t")))))
  (:method "getChangingConfigurations" "()I" () (:public) (java-return 0)))
(java-class "~DrawableContainer;"
  (:super "~Drawable;" :interfaces ("~Drawable$Callback;") :access (:public) :source t)
  (:field "state" "~DrawableContainer$DrawableContainerState;" (:private))
  (:field "current" "~Drawable;" (:private))
  (:fields "I" (:private) "currentIndex" "alpha")
  (:field "filter" "~ColorFilter;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "currentIndex" -1)
    (java-set-field "alpha" 255))
  (:set "setConstantState" "state" state (:protected))
  (:get "containerState" "state" ())
  (:method "selectDrawable" "(I)Z" (index) (:public)
    (when (dex-if-eq index (java-field "currentIndex")) (java-return 0))
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "setVisible" "(ZZ)Z" 0 0))
    (if (and
          (and (dex-if-nez (java-field "state")) (dex-if-gez index))
          (dex-if-lt index (dex-iget (java-field "state") "~DrawableContainer$DrawableContainerState;" "count"
                             "I")))
      (progn
        (java-set-field "current"
          (dex-aget-object
            (dex-iget-object (java-field "state") "~DrawableContainer$DrawableContainerState;" "drawables"
              "[~Drawable;") index))
        (java-set-field "currentIndex" index)
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setVisible" "(ZZ)Z"
          (dex-invoke-virtual this :self "isVisible" "()Z") 1)
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setAlpha" "(I)V" (java-field "alpha"))
        (when (dex-if-nez (java-field "filter"))
          (dex-invoke-virtual (java-field "current") "~Drawable;" "setColorFilter" "(~ColorFilter;)V"
            (java-field "filter")))
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setState" "([I)Z"
          (dex-invoke-virtual this :self "getState" "()[I"))
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setLevel" "(I)Z"
          (dex-invoke-virtual this :self "getLevel" "()I"))
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setBounds" "(~Rect;)V"
          (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setLayoutDirection" "(I)Z"
          (dex-invoke-virtual this :self "getLayoutDirection" "()I")))
      (progn (java-set-field "current" 0) (java-set-field "currentIndex" -1)))
    (dex-invoke-virtual this :self "invalidateSelf" "()V")
    (java-return 1))
  (:get "currentIndex" "currentIndex" ())
  (:get "getCurrent" "current")
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "draw" "(~Canvas;)V" canvas)))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (when (dex-if-ne (java-field "alpha") alpha)
      (progn
        (java-set-field "alpha" alpha)
        (when (dex-if-nez (java-field "current"))
          (dex-invoke-virtual (java-field "current") "~Drawable;" "setAlpha" "(I)V" alpha)))))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-set-field "filter" color-filter)
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "setColorFilter" "(~ColorFilter;)V" color-filter)))
  (:get "getColorFilter" "filter")
  (:method "getOpacity" "()I" () (:public)
    (java-return (if (and
                       (dex-if-nez (java-field "current"))
                       (dex-if-nez (dex-invoke-virtual (java-field "current") "~Drawable;" "isVisible" "()Z")))
                   (dex-invoke-virtual (java-field "current") "~Drawable;" "getOpacity" "()I")
                   (dex-sget "~PixelFormat;" "TRANSPARENT" "I"))))
  (:method "isStateful" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "state"))
                        (dex-if-nez (dex-invoke-virtual (java-field "state")
                                      "~DrawableContainer$DrawableContainerState;" "isStateful" "()Z"))))))
  (:method "jumpToCurrentState" "()V" () (:public)
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "jumpToCurrentState" "()V")))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (java-return (b2i (and
                        (dex-if-nez (java-field "current"))
                        (dex-if-nez (dex-invoke-virtual (java-field "current") "~Drawable;" "setState" "([I)Z"
                                      state))))))
  (:method "onLevelChange" "(I)Z" (level) (:protected)
    (java-return (b2i (and
                        (dex-if-nez (java-field "current"))
                        (dex-if-nez (dex-invoke-virtual (java-field "current") "~Drawable;" "setLevel" "(I)Z"
                                      level))))))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "setBounds" "(~Rect;)V" bounds)))
  (:method "onLayoutDirectionChanged" "(I)Z" (layout-direction) (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "current"))
                        (dex-if-nez (dex-invoke-virtual (java-field "current") "~Drawable;"
                                      "setLayoutDirection" "(I)Z" layout-direction))))))
  (:method "setVisible" "(ZZ)Z" (visible restart) (:public)
    (let ((changed (dex-invoke-super this "~Drawable;" "setVisible" "(ZZ)Z" visible restart)))
      (when (dex-if-nez (java-field "current"))
        (dex-invoke-virtual (java-field "current") "~Drawable;" "setVisible" "(ZZ)Z" visible restart))
      (java-return changed)))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (when (and
            (dex-if-nez (java-field "state"))
            (dex-if-nez (dex-iget-boolean (java-field "state") "~DrawableContainer$DrawableContainerState;"
                          "constantSize" "Z")))
      (java-return (dex-invoke-virtual (java-field "state") "~DrawableContainer$DrawableContainerState;"
                     "getConstantWidth" "()I")))
    (java-return (if (dex-if-nez (java-field "current"))
                   (dex-invoke-virtual (java-field "current") "~Drawable;" "getIntrinsicWidth" "()I")
                   -1)))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (when (and
            (dex-if-nez (java-field "state"))
            (dex-if-nez (dex-iget-boolean (java-field "state") "~DrawableContainer$DrawableContainerState;"
                          "constantSize" "Z")))
      (java-return (dex-invoke-virtual (java-field "state") "~DrawableContainer$DrawableContainerState;"
                     "getConstantHeight" "()I")))
    (java-return (if (dex-if-nez (java-field "current"))
                   (dex-invoke-virtual (java-field "current") "~Drawable;" "getIntrinsicHeight" "()I")
                   -1)))
  (:method "getPadding" "(~Rect;)Z" (padding) (:public)
    (java-return (if (dex-if-nez (java-field "current"))
                   (dex-invoke-virtual (java-field "current") "~Drawable;" "getPadding" "(~Rect;)Z" padding)
                   (dex-invoke-super this "~Drawable;" "getPadding" "(~Rect;)Z" padding))))
  (:method "getOpticalInsets" "()~Insets;" () (:public)
    (java-return (if (dex-if-nez (java-field "current"))
                   (dex-invoke-virtual (java-field "current") "~Drawable;" "getOpticalInsets" "()~Insets;")
                   (dex-sget-object "~Insets;" "NONE" "~Insets;"))))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "getOutline" "(~Outline;)V" outline)))
  (:method "setHotspot" "(FF)V" (x y) (:public)
    (when (dex-if-nez (java-field "current"))
      (dex-invoke-virtual (java-field "current") "~Drawable;" "setHotspot" "(FF)V" x y)))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public) (java-return (java-field "state")))
  (:method "invalidateDrawable" "(~Drawable;)V" (who) (:public)
    (when (dex-if-eq who (java-field "current")) (dex-invoke-virtual this :self "invalidateSelf" "()V")))
  (:method "scheduleDrawable" "(~Drawable;~Runnable;J)V" (who what when) (:public)
    (when (dex-if-eq who (java-field "current"))
      (dex-invoke-virtual this :self "scheduleSelf" "(~Runnable;J)V" what when)))
  (:method "unscheduleDrawable" "(~Drawable;~Runnable;)V" (who what) (:public)
    (when (dex-if-eq who (java-field "current"))
      (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" what))))
(java-class "~DrawableContainer$DrawableContainerState;"
  (:super "~Drawable$ConstantState;" :access (:public :static :abstract) :source t
    :outer "~DrawableContainer;")
  (:field "owner" "~DrawableContainer;" (:final))
  (:field "drawables" "[~Drawable;")
  (:field "count" "I")
  (:field "changingConfigurations" "I")
  (:field "constantSize" "Z")
  (:field "variablePadding" "Z")
  (:method "<init>" "(~DrawableContainer$DrawableContainerState;~DrawableContainer;~Resources;)V"
      (orig owner res) (:constructor)
    (dex-invoke-direct this "~Drawable$ConstantState;" "<init>" "()V")
    (java-set-field "drawables" (dex-new-array "[~Drawable;" 10))
    (java-set-field "owner" owner)
    (when (dex-if-nez orig)
      (progn
        (java-set-field "count" (dex-iget orig :self "count" "I"))
        (java-set-field "drawables"
          (dex-new-array "[~Drawable;"
            (dex-array-length (dex-iget-object orig :self "drawables" "[~Drawable;"))))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (java-field "count")) (setq i (dex-add-int i 1)))
            (let ((d (dex-aget-object (dex-iget-object orig :self "drawables" "[~Drawable;") i)))
              (let ((cs (if (dex-if-nez d)
                          (dex-invoke-virtual d "~Drawable;" "getConstantState" "()~Drawable$ConstantState;")
                          0)))
                (let* ((%array-3 (java-field "drawables")) (%index-4 i))
                  (dex-aput-object %array-3 %index-4
                    (if (dex-if-nez cs)
                      (dex-invoke-virtual cs "~Drawable$ConstantState;" "newDrawable"
                        "(~Resources;)~Drawable;" res)
                      d)))
                (when (and (dex-if-nez (dex-aget-object (java-field "drawables") i)) (dex-if-nez owner))
                  (dex-invoke-virtual (dex-aget-object (java-field "drawables") i) "~Drawable;" "setCallback"
                    "(~Drawable$Callback;)V" owner))))))
        (java-set-field "constantSize" (dex-iget-boolean orig :self "constantSize" "Z"))
        (java-set-field "variablePadding" (dex-iget-boolean orig :self "variablePadding" "Z")))))
  (:get "getChangingConfigurations" "changingConfigurations")
  (:method "addChild" "(~Drawable;)I" (dr) (:public :final)
    (when (dex-if-ge (java-field "count") (dex-array-length (java-field "drawables")))
      (java-set-field "drawables"
        (dex-check-cast "[~Drawable;"
          (dex-invoke-static "~Arrays;" "copyOf" "([~Object;I)[~Object;" (java-field "drawables")
            (dex-mul-int (java-field "count") 2)))))
    (dex-invoke-virtual dr "~Drawable;" "mutate" "()~Drawable;")
    (dex-invoke-virtual dr "~Drawable;" "setVisible" "(ZZ)Z" 0 1)
    (dex-invoke-virtual dr "~Drawable;" "setCallback" "(~Drawable$Callback;)V" (java-field "owner"))
    (let* ((%array-1 (java-field "drawables")) (%index-2 (java-field "count")))
      (dex-aput-object %array-1 %index-2 dr))
    (java-set-field "changingConfigurations"
      (dex-or-int (java-field "changingConfigurations")
        (dex-invoke-virtual dr "~Drawable;" "getChangingConfigurations" "()I")))
    (java-return (let* ((%old-3 (java-field "count")) (%new-4 (dex-add-int %old-3 1)))
                   (java-set-field "count" %new-4)
                   %old-3)))
  (:method "getCapacity" "()I" () (:public :final) (java-return (dex-array-length (java-field "drawables"))))
  (:get "getChildCount" "count" (:public :final))
  (:get "getChildren" "drawables" (:public :final))
  (:method "getChild" "(I)~Drawable;" (index) (:public :final)
    (java-return (if (and (dex-if-gez index) (dex-if-lt index (java-field "count")))
                   (dex-aget-object (java-field "drawables") index)
                   0)))
  (:set "setVariablePadding" "variablePadding" variable (:public :final))
  (:set "setConstantSize" "constantSize" constant (:public :final))
  (:get "isConstantSize" "constantSize" (:public :final))
  (:method "getConstantWidth" "()I" () (:public :final)
    (let ((w -1))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (java-field "count")) (setq i (dex-add-int i 1)))
          (setq w (dex-invoke-static "~Math;" "max" "(II)I" w
                    (dex-invoke-virtual (dex-aget-object (java-field "drawables") i) "~Drawable;"
                      "getIntrinsicWidth" "()I")))))
      (java-return w)))
  (:method "getConstantHeight" "()I" () (:public :final)
    (let ((h -1))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (java-field "count")) (setq i (dex-add-int i 1)))
          (setq h (dex-invoke-static "~Math;" "max" "(II)I" h
                    (dex-invoke-virtual (dex-aget-object (java-field "drawables") i) "~Drawable;"
                      "getIntrinsicHeight" "()I")))))
      (java-return h)))
  (:method "isStateful" "()Z" () (:public :final)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "count")) (setq i (dex-add-int i 1)))
        (when (dex-if-nez (dex-invoke-virtual (dex-aget-object (java-field "drawables") i) "~Drawable;"
                            "isStateful" "()Z"))
          (java-return 1))))
    (java-return 0)))
(java-class "~DrawableWrapper;"
  (:super "~Drawable;" :interfaces ("~Drawable$Callback;") :access (:public :abstract) :source t)
  (:field "drawable" "~Drawable;" (:private))
  (:method "<init>" "(~Drawable;)V" (dr) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-self "setDrawable" this dr))
  (:method "setDrawable" "(~Drawable;)V" (dr) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setCallback" "(~Drawable$Callback;)V" 0))
    (java-set-field "drawable" dr)
    (when (dex-if-nez dr)
      (progn
        (dex-invoke-virtual dr "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
        (dex-invoke-virtual dr "~Drawable;" "setVisible" "(ZZ)Z"
          (dex-invoke-virtual this :self "isVisible" "()Z") 1)
        (dex-invoke-virtual dr "~Drawable;" "setState" "([I)Z"
          (dex-invoke-virtual this :self "getState" "()[I"))
        (dex-invoke-virtual dr "~Drawable;" "setLevel" "(I)Z" (dex-invoke-virtual this :self "getLevel" "()I"))
        (dex-invoke-virtual dr "~Drawable;" "setBounds" "(~Rect;)V"
          (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
        (dex-invoke-virtual dr "~Drawable;" "setLayoutDirection" "(I)Z"
          (dex-invoke-virtual this :self "getLayoutDirection" "()I"))))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getDrawable" "drawable")
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "draw" "(~Canvas;)V" canvas)))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setAlpha" "(I)V" alpha)))
  (:method "getAlpha" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getAlpha" "()I")
                   255)))
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setColorFilter" "(~ColorFilter;)V"
        color-filter)))
  (:method "getColorFilter" "()~ColorFilter;" () (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getColorFilter" "()~ColorFilter;")
                   0)))
  (:method "setTintList" "(~ColorStateList;)V" (tint) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setTintList" "(~ColorStateList;)V" tint)))
  (:method "setTintMode" "(~PorterDuff$Mode;)V" (mode) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" mode)))
  (:method "getOpacity" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getOpacity" "()I")
                   (dex-sget "~PixelFormat;" "TRANSPARENT" "I"))))
  (:method "isStateful" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "drawable"))
                        (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;" "isStateful"
                                      "()Z"))))))
  (:method "jumpToCurrentState" "()V" () (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "jumpToCurrentState" "()V")))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (when (or
            (dex-if-eqz (java-field "drawable"))
            (not (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;" "isStateful" "()Z"))))
      (java-return 0))
    (let ((changed (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setState" "([I)Z" state)))
      (when (dex-if-nez changed)
        (java-self "onBoundsChange" this (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (java-return changed)))
  (:method "onLevelChange" "(I)Z" (level) (:protected)
    (java-return (b2i (and
                        (dex-if-nez (java-field "drawable"))
                        (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setLevel" "(I)Z"
                                      level))))))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setBounds" "(~Rect;)V" bounds)))
  (:method "onLayoutDirectionChanged" "(I)Z" (layout-direction) (:public)
    (java-return (b2i (and
                        (dex-if-nez (java-field "drawable"))
                        (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;"
                                      "setLayoutDirection" "(I)Z" layout-direction))))))
  (:method "setVisible" "(ZZ)Z" (visible restart) (:public)
    (let ((changed (dex-invoke-super this "~Drawable;" "setVisible" "(ZZ)Z" visible restart)))
      (java-return (b2i (or
                          (and
                            (dex-if-nez (java-field "drawable"))
                            (dex-if-nez (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setVisible"
                                          "(ZZ)Z" visible restart)))
                          (dex-if-nez changed))))))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getIntrinsicWidth" "()I")
                   -1)))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getIntrinsicHeight" "()I")
                   -1)))
  (:method "getPadding" "(~Rect;)Z" (padding) (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getPadding" "(~Rect;)Z" padding)
                   (dex-invoke-super this "~Drawable;" "getPadding" "(~Rect;)Z" padding))))
  (:method "getOpticalInsets" "()~Insets;" () (:public)
    (java-return (if (dex-if-nez (java-field "drawable"))
                   (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getOpticalInsets" "()~Insets;")
                   (dex-sget-object "~Insets;" "NONE" "~Insets;"))))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (if (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "getOutline" "(~Outline;)V" outline)
      (dex-invoke-super this "~Drawable;" "getOutline" "(~Outline;)V" outline)))
  (:method "setHotspot" "(FF)V" (x y) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setHotspot" "(FF)V" x y)))
  (:method "setHotspotBounds" "(IIII)V" (left top right bottom) (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "setHotspotBounds" "(IIII)V" left top right
        bottom)))
  (:method "mutate" "()~Drawable;" () (:public)
    (when (dex-if-nez (java-field "drawable"))
      (dex-invoke-virtual (java-field "drawable") "~Drawable;" "mutate" "()~Drawable;"))
    (java-return this))
  (:method "invalidateDrawable" "(~Drawable;)V" (who) (:public)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "scheduleDrawable" "(~Drawable;~Runnable;J)V" (who what when) (:public)
    (dex-invoke-virtual this :self "scheduleSelf" "(~Runnable;J)V" what when))
  (:method "unscheduleDrawable" "(~Drawable;~Runnable;)V" (who what) (:public)
    (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" what)))
(java-class "~DrawableXml;"
  (:super "~Object;" :access (:final) :source t)
  (:field "ANDROID" "~String;" (:static :final)
    (dex-const-string "http://schemas.android.com/apk/res/android"))
  (:super-init "()V" () (:private :constructor))
  (:method "obtain" "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" (r theme attrs ids) (:static)
    (java-return (if (dex-if-nez theme)
                   (dex-invoke-virtual theme "~Resources$Theme;" "obtainStyledAttributes"
                     "(~AttributeSet;[III)~TypedArray;" attrs ids 0 0)
                   (dex-invoke-virtual r "~Resources;" "obtainAttributes" "(~AttributeSet;[I)~TypedArray;"
                     attrs ids))))
  (:method "child" "(~XmlPullParser;I)Z" (parser depth) (:static)
    (let ((type 0))
      (java-loop ((dex-if-ne (setq type (dex-invoke-interface parser "~XmlPullParser;" "next" "()I"))
                    (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))
        (when (and
                (dex-if-eq type (dex-sget "~XmlPullParser;" "END_TAG" "I"))
                (dex-if-le (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I") depth))
          (java-return 0))
        (when (and
                (dex-if-eq type (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                (dex-if-eq (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")
                  (dex-add-int depth 1)))
          (java-return 1)))
      (java-return 0)))
  (:method "skip" "(~XmlPullParser;)V" (parser) (:static)
    (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
      (java-loop ((dex-if-nez (java-static "child" parser depth))))))
  (:method "itemDrawable" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;~TypedArray;I)~Drawable;"
      (r parser attrs theme a index) (:static)
    (let ((d (if (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" index))
               (java-static "drawableOf" r a index theme)
               0)))
      (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
        (java-loop ((dex-if-nez (java-static "child" parser depth)))
          (if (dex-if-eqz d)
            (setq d (dex-invoke-static "~Drawable;" "createFromXmlInner"
                      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)~Drawable;" r parser attrs
                      theme))
            (java-static "skip" parser)))
        (java-return d))))
  (:method "drawableOf" "(~Resources;~TypedArray;I~Resources$Theme;)~Drawable;" (r a index theme) (:static)
    (let ((id (dex-invoke-virtual a "~TypedArray;" "getResourceId" "(II)I" index 0)))
      (when (dex-if-nez id)
        (java-return (dex-invoke-virtual r "~Resources;" "getDrawable" "(I~Resources$Theme;)~Drawable;" id
                       theme)))
      (java-return (dex-invoke-virtual a "~TypedArray;" "getDrawable" "(I)~Drawable;" index))))
  (:method "stateSet" "(~AttributeSet;)[I" (attrs) (:static)
    (let ((states (dex-new-array "[I" (dex-invoke-interface attrs "~AttributeSet;" "getAttributeCount" "()I"))))
      (let ((n 0))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-interface attrs "~AttributeSet;" "getAttributeCount" "()I"))
                      (setq i (dex-add-int i 1)))
            (let ((name (dex-invoke-interface attrs "~AttributeSet;" "getAttributeName" "(I)~String;" i)))
              (let ((res (dex-invoke-interface attrs "~AttributeSet;" "getAttributeNameResource" "(I)I" i)))
                (when (or
                        (or (dex-if-eqz res) (dex-if-eqz name))
                        (not (dex-if-nez (dex-invoke-virtual name "~String;" "startsWith" "(~String;)Z"
                                           (dex-const-string "state_")))))
                  (return-from continue))
                (let* ((%array-3 states)
                       (%index-4 (let* ((%old-5 n) (%new-6 (dex-add-int %old-5 1))) (setq n %new-6) %old-5)))
                  (dex-aput %array-3 %index-4
                    (if (dex-if-nez (dex-invoke-interface attrs "~AttributeSet;" "getAttributeBooleanValue"
                                      "(IZ)Z" i 0))
                      res
                      (dex-neg-int res))))))))
        (java-return (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" states n)))))
  (:method "dimensionOrFraction" "(~TypedArray;IFF)F" (a index base def) (:static)
    (let ((v (dex-invoke-virtual a "~TypedArray;" "peekValue" "(I)~TypedValue;" index)))
      (when (dex-if-eqz v) (java-return def))
      (when (dex-if-eq (dex-iget v "~TypedValue;" "type" "I") (dex-sget "~TypedValue;" "TYPE_FRACTION" "I"))
        (java-return (dex-invoke-virtual v "~TypedValue;" "getFraction" "(FF)F" base base)))
      (java-return (dex-invoke-virtual a "~TypedArray;" "getDimension" "(IF)F" index def)))))
(java-class "~GradientDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:consts ("RECTANGLE" 0) ("OVAL" 1) ("LINE" 2) ("RING" 3) ("LINEAR_GRADIENT" 0) ("RADIAL_GRADIENT" 1)
    ("SWEEP_GRADIENT" 2))
  (:field "fill" "~Paint;" (:private :final))
  (:field "stroke" "~Paint;" (:private))
  (:fields "I" (:private) "shape" "gradientType" "width" "height" "alpha" "baseColor")
  (:field "orientation" "~GradientDrawable$Orientation;" (:private))
  (:field "colors" "[I" (:private))
  (:field "offsets" "[F" (:private))
  (:field "solid" "~ColorStateList;" (:private))
  (:fields "F" (:private) "radius" "gradientRadius")
  (:field "radii" "[F" (:private))
  (:field "filter" "~ColorFilter;" (:private))
  (:field "shaderDirty" "Z" (:private))
  (:field "rect" "~RectF;" (:private :final))
  (:field "path" "~Path;" (:private :final))
  (:field "padding" "~Rect;" (:private))
  (:fields "F" (:private) "centerX" "centerY")
  (:fields "[I" (:private :static :final) "SHAPE_ATTRS" "SOLID_ATTRS" "STROKE_ATTRS" "CORNERS_ATTRS"
    "PADDING_ATTRS" "SIZE_ATTRS" "GRADIENT_ATTRS")
  (:field "strokeColors" "~ColorStateList;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~GradientDrawable$Orientation;[I)V"
      (dex-sget-object "~GradientDrawable$Orientation;" "TOP_BOTTOM" "~GradientDrawable$Orientation;") 0))
  (:method "<init>" "(~GradientDrawable$Orientation;[I)V" (orientation colors) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "fill" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "shape" (java-sget "RECTANGLE"))
    (java-set-field "gradientType" (java-sget "LINEAR_GRADIENT"))
    (java-set-field "width" -1)
    (java-set-field "height" -1)
    (java-set-field "alpha" 255)
    (java-set-field "orientation"
      (dex-sget-object "~GradientDrawable$Orientation;" "TOP_BOTTOM" "~GradientDrawable$Orientation;"))
    (java-set-field "gradientRadius" (dex-const-float #x3F000000))
    (java-set-field "shaderDirty" 1)
    (java-set-field "rect" (java-new "~RectF;" "()V"))
    (java-set-field "path" (java-new "~Path;" "()V"))
    (java-set-field "centerX" (dex-const-float #x3F000000))
    (java-set-field "centerY" (dex-const-float #x3F000000))
    (java-set-field "orientation" orientation)
    (java-set-field "colors" colors))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~Drawable;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-sget "SHAPE_ATTRS"))))
      (dex-try
        (java-set-field "shape" (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 0
                                  (java-sget "RECTANGLE")))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
      (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
        (java-loop ((dex-if-nez (dex-invoke-static "~DrawableXml;" "child" "(~XmlPullParser;I)Z" parser depth)))
          (block break-3
            (let ((%switch-4 (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;")))
              (tagbody
                (dex-string-switch %switch-4 (("solid") case-5) (("stroke") case-6) (("corners") case-7)
                  (("padding") case-8) (("size") case-9) (("gradient") case-10) (:default case-21))
                case-5
                (setq a (dex-invoke-static "~DrawableXml;" "obtain"
                          "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                          (java-sget "SOLID_ATTRS")))
                (let ((c (dex-invoke-virtual a "~TypedArray;" "getColorStateList" "(I)~ColorStateList;" 0)))
                  (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")
                  (dex-invoke-virtual this :self "setColor" "(~ColorStateList;)V"
                    (if (dex-if-nez c)
                      c
                      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" 0))))
                (return-from break-3)
                case-6
                (setq a (dex-invoke-static "~DrawableXml;" "obtain"
                          "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                          (java-sget "STROKE_ATTRS")))
                (let ((w (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 0 0)))
                  (let ((c-2 (dex-invoke-virtual a "~TypedArray;" "getColorStateList" "(I)~ColorStateList;" 1)))
                    (let ((dash-width (dex-invoke-virtual a "~TypedArray;" "getDimension" "(IF)F" 2
                                        (dex-int-to-float 0))))
                      (let ((dash-gap (dex-invoke-virtual a "~TypedArray;" "getDimension" "(IF)F" 3
                                        (dex-int-to-float 0))))
                        (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")
                        (java-set-field "strokeColors" c-2)
                        (dex-invoke-virtual this :self "setStroke" "(IIFF)V" w
                          (if (dex-if-nez c-2)
                            (dex-invoke-virtual c-2 "~ColorStateList;" "getColorForState" "([II)I"
                              (dex-invoke-virtual this :self "getState" "()[I")
                              (dex-invoke-virtual c-2 "~ColorStateList;" "getDefaultColor" "()I"))
                            0) dash-width dash-gap)))))
                (return-from break-3)
                case-7
                (setq a (dex-invoke-static "~DrawableXml;" "obtain"
                          "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                          (java-sget "CORNERS_ATTRS")))
                (let ((all (dex-int-to-float (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize"
                                               "(II)I" 0 0))))
                  (let ((tl (dex-int-to-float (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize"
                                                "(II)I" 1 (dex-float-to-int all)))))
                    (let ((tr (dex-int-to-float (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize"
                                                  "(II)I" 2 (dex-float-to-int all)))))
                      (let ((bl (dex-int-to-float (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize"
                                                    "(II)I" 3 (dex-float-to-int all)))))
                        (let ((br (dex-int-to-float (dex-invoke-virtual a "~TypedArray;"
                                                      "getDimensionPixelSize" "(II)I" 4 (dex-float-to-int all)))))
                          (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")
                          (if (and
                                (and
                                  (and
                                    (dex-if-eqz (dex-cmpl-float tl all))
                                    (dex-if-eqz (dex-cmpl-float tr all)))
                                  (dex-if-eqz (dex-cmpl-float bl all)))
                                (dex-if-eqz (dex-cmpl-float br all)))
                            (java-self "setCornerRadius" this all)
                            (java-self "setCornerRadii" this (java-array "[F" tl tl tr tr br br bl bl))))))))
                (return-from break-3)
                case-8
                (setq a (dex-invoke-static "~DrawableXml;" "obtain"
                          "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                          (java-sget "PADDING_ATTRS")))
                (java-set-field "padding"
                  (java-new "~Rect;" "(IIII)V"
                    (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 0 0)
                    (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 1 0)
                    (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 2 0)
                    (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 3 0)))
                (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")
                (return-from break-3)
                case-9
                (setq a (dex-invoke-static "~DrawableXml;" "obtain"
                          "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                          (java-sget "SIZE_ATTRS")))
                (java-set-field "width" (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 0
                                          -1))
                (java-set-field "height" (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I"
                                           1 -1))
                (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")
                (return-from break-3)
                case-10
                (setq a (dex-invoke-static "~DrawableXml;" "obtain"
                          "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                          (java-sget "GRADIENT_ATTRS")))
                (let ((start (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 0 0)))
                  (let ((end (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 2 0)))
                    (java-set-field "colors" (if (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue"
                                                               "(I)Z" 1))
                                               (java-array "[I" start
                                                 (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 1 0)
                                                 end)
                                               (java-array "[I" start end)))
                    (java-set-field "solid" 0)
                    (let ((angle (dex-rem-int
                                   (dex-add-int
                                     (dex-rem-int
                                       (dex-float-to-int (dex-invoke-virtual a "~TypedArray;" "getFloat"
                                                           "(IF)F" 3 (dex-int-to-float 0))) 360) 360) 360)))
                      (java-set-field "orientation"
                        (block switch-11
                          (let ((%switch-12 (dex-div-int angle 45)))
                            (tagbody
                              (dex-sparse-switch %switch-12 ((1) case-13) ((2) case-14) ((3) case-15)
                                ((4) case-16) ((5) case-17) ((6) case-18) ((7) case-19) (:default case-20))
                              case-13
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;" "BL_TR"
                                                       "~GradientDrawable$Orientation;"))
                              case-14
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;"
                                                       "BOTTOM_TOP" "~GradientDrawable$Orientation;"))
                              case-15
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;" "BR_TL"
                                                       "~GradientDrawable$Orientation;"))
                              case-16
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;"
                                                       "RIGHT_LEFT" "~GradientDrawable$Orientation;"))
                              case-17
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;" "TR_BL"
                                                       "~GradientDrawable$Orientation;"))
                              case-18
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;"
                                                       "TOP_BOTTOM" "~GradientDrawable$Orientation;"))
                              case-19
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;" "TL_BR"
                                                       "~GradientDrawable$Orientation;"))
                              case-20
                              (return-from switch-11 (dex-sget-object "~GradientDrawable$Orientation;"
                                                       "LEFT_RIGHT" "~GradientDrawable$Orientation;"))))))
                      (java-set-field "gradientType"
                        (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 4 (java-sget "LINEAR_GRADIENT")))
                      (java-set-field "centerX"
                        (dex-invoke-static "~DrawableXml;" "dimensionOrFraction" "(~TypedArray;IFF)F" a 5
                          (dex-int-to-float 1) (dex-const-float #x3F000000)))
                      (java-set-field "centerY"
                        (dex-invoke-static "~DrawableXml;" "dimensionOrFraction" "(~TypedArray;IFF)F" a 6
                          (dex-int-to-float 1) (dex-const-float #x3F000000)))
                      (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 7))
                        (java-set-field "gradientRadius"
                          (dex-invoke-static "~DrawableXml;" "dimensionOrFraction" "(~TypedArray;IFF)F" a 7
                            (dex-int-to-float 1) (java-field "gradientRadius"))))
                      (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")
                      (java-set-field "shaderDirty" 1))))
                (return-from break-3)
                case-21
                (return-from break-3))))
          (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)))))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public)
    (when (dex-if-nez (dex-invoke-virtual this :self "fromResource" "()Z"))
      (java-return (dex-invoke-super this "~Drawable;" "getConstantState" "()~Drawable$ConstantState;")))
    (java-return (java-new "~GradientDrawable$1;" "(~GradientDrawable;)V" this)))
  (:method "getPadding" "(~Rect;)Z" (out) (:public)
    (when (dex-if-eqz (java-field "padding"))
      (java-return (dex-invoke-super this "~Drawable;" "getPadding" "(~Rect;)Z" out)))
    (dex-invoke-virtual out "~Rect;" "set" "(~Rect;)V" (java-field "padding"))
    (java-return 1))
  (:method "setShape" "(I)V" (shape) (:public)
    (java-set-field "shape" shape)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getShape" "shape")
  (:method "setSize" "(II)V" (width height) (:public)
    (java-set-field "width" width)
    (java-set-field "height" height)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "setColor" "(I)V" (argb) (:public)
    (dex-invoke-virtual this :self "setColor" "(~ColorStateList;)V"
      (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" argb)))
  (:method "setColor" "(~ColorStateList;)V" (color-state-list) (:public)
    (java-set-field "solid" color-state-list)
    (java-set-field "colors" 0)
    (java-set-field "offsets" 0)
    (java-set-field "shaderDirty" 1)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getColor" "solid")
  (:method "setColors" "([I)V" (colors) (:public)
    (dex-invoke-virtual this :self "setColors" "([I[F)V" colors 0))
  (:method "setColors" "([I[F)V" (colors offsets) (:public)
    (java-set-field "colors" colors)
    (java-set-field "offsets" offsets)
    (java-set-field "solid" 0)
    (java-set-field "shaderDirty" 1)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "getColors" "()[I" () (:public)
    (java-return (if (dex-if-nez (java-field "colors"))
                   (dex-check-cast "[I" (dex-invoke-virtual (java-field "colors") "[I" "clone" "()~Object;"))
                   0)))
  (:method "setOrientation" "(~GradientDrawable$Orientation;)V" (orientation) (:public)
    (java-set-field "orientation" orientation)
    (java-set-field "shaderDirty" 1)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getOrientation" "orientation")
  (:method "setGradientType" "(I)V" (gradient) (:public)
    (java-set-field "gradientType" gradient)
    (java-set-field "shaderDirty" 1)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getGradientType" "gradientType")
  (:method "setGradientRadius" "(F)V" (gradient-radius) (:public)
    (java-set-field "gradientRadius" gradient-radius)
    (java-set-field "shaderDirty" 1)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getGradientRadius" "gradientRadius")
  (:method "setGradientCenter" "(FF)V" (x y) (:public)
    (java-set-field "centerX" x)
    (java-set-field "centerY" y)
    (java-set-field "shaderDirty" 1)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getGradientCenterX" "centerX")
  (:get "getGradientCenterY" "centerY")
  (:method "setCornerRadius" "(F)V" (radius) (:public)
    (java-set-field "radius" (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0) radius))
    (java-set-field "radii" 0)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getCornerRadius" "radius")
  (:method "setCornerRadii" "([F)V" (radii) (:public)
    (java-set-field "radii" (if (dex-if-nez radii)
                              (dex-check-cast "[F" (dex-invoke-virtual radii "[F" "clone" "()~Object;"))
                              0))
    (when (dex-if-eqz radii) (java-set-field "radius" (dex-int-to-float 0)))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "getCornerRadii" "()[F" () (:public)
    (java-return (if (dex-if-nez (java-field "radii"))
                   (dex-check-cast "[F" (dex-invoke-virtual (java-field "radii") "[F" "clone" "()~Object;"))
                   0)))
  (:method "setStroke" "(II)V" (width color) (:public)
    (dex-invoke-virtual this :self "setStroke" "(IIFF)V" width color (dex-int-to-float 0) (dex-int-to-float 0)))
  (:method "setStroke" "(I~ColorStateList;)V" (width color-state-list) (:public)
    (dex-invoke-virtual this :self "setStroke" "(II)V" width
      (dex-invoke-virtual color-state-list "~ColorStateList;" "getColorForState" "([II)I"
        (dex-invoke-virtual this :self "getState" "()[I") 0)))
  (:method "setStroke" "(IIFF)V" (width color dash-width dash-gap) (:public)
    (when (dex-if-eqz (java-field "stroke"))
      (progn
        (java-set-field "stroke" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
        (dex-invoke-virtual (java-field "stroke") "~Paint;" "setStyle" "(~Paint$Style;)V"
          (dex-sget-object "~Paint$Style;" "STROKE" "~Paint$Style;"))))
    (dex-invoke-virtual (java-field "stroke") "~Paint;" "setStrokeWidth" "(F)V" (dex-int-to-float width))
    (dex-invoke-virtual (java-field "stroke") "~Paint;" "setColor" "(I)V" color)
    (dex-invoke-virtual (java-field "stroke") "~Paint;" "setPathEffect" "(~PathEffect;)~PathEffect;"
      (if (dex-if-gtz (dex-cmpl-float dash-width (dex-int-to-float 0)))
        (java-new "~DashPathEffect;" "([FF)V" (java-array "[F" dash-width dash-gap) (dex-int-to-float 0))
        0))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "gradient" "(~RectF;)~Shader;" (r) (:private)
    (when (or (dex-if-eqz (java-field "colors")) (dex-if-lt (dex-array-length (java-field "colors")) 2))
      (java-return 0))
    (block break-1
      (let ((%switch-2 (java-field "gradientType")))
        (tagbody
          (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) (:default case-5))
          case-3
          (java-return (java-new "~RadialGradient;" "(FFF[I[F~Shader$TileMode;)V"
                         (dex-add-float (dex-iget r "~RectF;" "left" "F")
                           (dex-mul-float (java-field "centerX")
                             (dex-invoke-virtual r "~RectF;" "width" "()F")))
                         (dex-add-float (dex-iget r "~RectF;" "top" "F")
                           (dex-mul-float (java-field "centerY")
                             (dex-invoke-virtual r "~RectF;" "height" "()F")))
                         (dex-invoke-static "~Math;" "max" "(FF)F"
                           (if (dex-if-ltz (dex-cmpg-float (java-field "gradientRadius") (dex-int-to-float 1)))
                             (dex-mul-float (java-field "gradientRadius")
                               (dex-invoke-static "~Math;" "min" "(FF)F"
                                 (dex-invoke-virtual r "~RectF;" "width" "()F")
                                 (dex-invoke-virtual r "~RectF;" "height" "()F")))
                             (java-field "gradientRadius")) (dex-const-float #x3A83126F))
                         (java-field "colors") (java-field "offsets")
                         (dex-sget-object "~Shader$TileMode;" "CLAMP" "~Shader$TileMode;")))
          case-4
          (java-return (java-new "~SweepGradient;" "(FF[I[F)V"
                         (dex-add-float (dex-iget r "~RectF;" "left" "F")
                           (dex-mul-float (java-field "centerX")
                             (dex-invoke-virtual r "~RectF;" "width" "()F")))
                         (dex-add-float (dex-iget r "~RectF;" "top" "F")
                           (dex-mul-float (java-field "centerY")
                             (dex-invoke-virtual r "~RectF;" "height" "()F"))) (java-field "colors")
                         (java-field "offsets")))
          case-5
          (let ((x0 0))
            (let ((y0 0))
              (let ((x1 0))
                (let ((y1 0))
                  (block break-6
                    (let ((%switch-7 (dex-invoke-virtual (java-field "orientation")
                                       "~GradientDrawable$Orientation;" "ordinal" "()I")))
                      (tagbody
                        (dex-sparse-switch %switch-7 ((1) case-8) ((2) case-9) ((3) case-10) ((4) case-11)
                          ((5) case-12) ((6) case-13) ((7) case-14) (:default case-15))
                        case-8
                        (setq x0 (dex-iget r "~RectF;" "right" "F"))
                        (setq y0 (dex-iget r "~RectF;" "top" "F"))
                        (setq x1 (dex-iget r "~RectF;" "left" "F"))
                        (setq y1 (dex-iget r "~RectF;" "bottom" "F"))
                        (return-from break-6)
                        case-9
                        (setq x0 (dex-iget r "~RectF;" "right" "F"))
                        (setq y0 (dex-iget r "~RectF;" "top" "F"))
                        (setq x1 (dex-iget r "~RectF;" "left" "F"))
                        (setq y1 (dex-iget r "~RectF;" "top" "F"))
                        (return-from break-6)
                        case-10
                        (setq x0 (dex-iget r "~RectF;" "right" "F"))
                        (setq y0 (dex-iget r "~RectF;" "bottom" "F"))
                        (setq x1 (dex-iget r "~RectF;" "left" "F"))
                        (setq y1 (dex-iget r "~RectF;" "top" "F"))
                        (return-from break-6)
                        case-11
                        (setq x0 (dex-iget r "~RectF;" "left" "F"))
                        (setq y0 (dex-iget r "~RectF;" "bottom" "F"))
                        (setq x1 (dex-iget r "~RectF;" "left" "F"))
                        (setq y1 (dex-iget r "~RectF;" "top" "F"))
                        (return-from break-6)
                        case-12
                        (setq x0 (dex-iget r "~RectF;" "left" "F"))
                        (setq y0 (dex-iget r "~RectF;" "bottom" "F"))
                        (setq x1 (dex-iget r "~RectF;" "right" "F"))
                        (setq y1 (dex-iget r "~RectF;" "top" "F"))
                        (return-from break-6)
                        case-13
                        (setq x0 (dex-iget r "~RectF;" "left" "F"))
                        (setq y0 (dex-iget r "~RectF;" "top" "F"))
                        (setq x1 (dex-iget r "~RectF;" "right" "F"))
                        (setq y1 (dex-iget r "~RectF;" "top" "F"))
                        (return-from break-6)
                        case-14
                        (setq x0 (dex-iget r "~RectF;" "left" "F"))
                        (setq y0 (dex-iget r "~RectF;" "top" "F"))
                        (setq x1 (dex-iget r "~RectF;" "right" "F"))
                        (setq y1 (dex-iget r "~RectF;" "bottom" "F"))
                        (return-from break-6)
                        case-15
                        (setq x0 (dex-iget r "~RectF;" "left" "F"))
                        (setq y0 (dex-iget r "~RectF;" "top" "F"))
                        (setq x1 (dex-iget r "~RectF;" "left" "F"))
                        (setq y1 (dex-iget r "~RectF;" "bottom" "F"))
                        (return-from break-6))))
                  (java-return (java-new "~LinearGradient;" "(FFFF[I[F~Shader$TileMode;)V" x0 y0 x1 y1
                                 (java-field "colors") (java-field "offsets")
                                 (dex-sget-object "~Shader$TileMode;" "CLAMP" "~Shader$TileMode;")))))))))))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected) (java-set-field "shaderDirty" 1))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (let ((changed 0))
      (when (and
              (and
                (dex-if-nez (java-field "strokeColors"))
                (dex-if-nez (dex-invoke-virtual (java-field "strokeColors") "~ColorStateList;" "isStateful"
                              "()Z")))
              (dex-if-nez (java-field "stroke")))
        (let ((c (dex-invoke-virtual (java-field "strokeColors") "~ColorStateList;" "getColorForState"
                   "([II)I" state (dex-invoke-virtual (java-field "strokeColors") "~ColorStateList;"
                                    "getDefaultColor" "()I"))))
          (when (dex-if-ne c (dex-invoke-virtual (java-field "stroke") "~Paint;" "getColor" "()I"))
            (progn (dex-invoke-virtual (java-field "stroke") "~Paint;" "setColor" "(I)V" c) (setq changed 1)))))
      (when (or
              (dex-if-eqz (java-field "solid"))
              (not (dex-if-nez (dex-invoke-virtual (java-field "solid") "~ColorStateList;" "isStateful" "()Z"))))
        (java-return changed))
      (java-set-field "shaderDirty" 1)
      (java-return 1)))
  (:method "isStateful" "()Z" () (:public)
    (java-return (b2i (or
                        (and
                          (dex-if-nez (java-field "solid"))
                          (dex-if-nez (dex-invoke-virtual (java-field "solid") "~ColorStateList;" "isStateful"
                                        "()Z")))
                        (and
                          (dex-if-nez (java-field "strokeColors"))
                          (dex-if-nez (dex-invoke-virtual (java-field "strokeColors") "~ColorStateList;"
                                        "isStateful" "()Z")))))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((inset (if (dex-if-nez (java-field "stroke"))
                   (dex-div-float (dex-invoke-virtual (java-field "stroke") "~Paint;" "getStrokeWidth" "()F")
                     (dex-int-to-float 2))
                   (dex-int-to-float 0))))
      (dex-invoke-virtual (java-field "rect") "~RectF;" "set" "(~Rect;)V"
        (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
      (dex-invoke-virtual (java-field "rect") "~RectF;" "inset" "(FF)V" inset inset)
      (when (dex-if-nez (java-field "shaderDirty"))
        (progn
          (dex-invoke-virtual (java-field "fill") "~Paint;" "setShader" "(~Shader;)~Shader;"
            (java-self "gradient" this (java-field "rect")))
          (java-set-field "baseColor"
            (if (dex-if-nez (java-field "solid"))
              (dex-invoke-virtual (java-field "solid") "~ColorStateList;" "getColorForState" "([II)I"
                (dex-invoke-virtual this :self "getState" "()[I") 0)
              (if (or
                    (dex-if-eqz (java-field "colors"))
                    (dex-if-eqz (dex-array-length (java-field "colors"))))
                0
                (if (dex-if-eq (dex-array-length (java-field "colors")) 1)
                  (dex-aget (java-field "colors") 0)
                  -16777216))))
          (java-set-field "shaderDirty" 0)))
      (dex-invoke-virtual (java-field "fill") "~Paint;" "setColor" "(I)V" (java-field "baseColor"))
      (dex-invoke-virtual (java-field "fill") "~Paint;" "setAlpha" "(I)V"
        (dex-div-int (dex-mul-int (dex-ushr-int (java-field "baseColor") 24) (java-field "alpha")) 255))
      (dex-invoke-virtual (java-field "fill") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
        (java-field "filter"))
      (when (dex-if-nez (java-field "stroke"))
        (dex-invoke-virtual (java-field "stroke") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
          (java-field "filter")))
      (let ((has-fill (b2i (or
                             (dex-if-nez (dex-invoke-virtual (java-field "fill") "~Paint;" "getShader"
                                           "()~Shader;"))
                             (dex-if-nez (dex-ushr-int
                                           (dex-invoke-virtual (java-field "fill") "~Paint;" "getColor" "()I")
                                           24))))))
        (block break-1
          (let ((%switch-2 (java-field "shape")))
            (tagbody
              (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) ((3) case-5) (:default case-6))
              case-3
              (when (dex-if-nez has-fill)
                (dex-invoke-virtual canvas "~Canvas;" "drawOval" "(~RectF;~Paint;)V" (java-field "rect")
                  (java-field "fill")))
              (when (dex-if-nez (java-field "stroke"))
                (dex-invoke-virtual canvas "~Canvas;" "drawOval" "(~RectF;~Paint;)V" (java-field "rect")
                  (java-field "stroke")))
              (return-from break-1)
              case-4
              (when (dex-if-nez (java-field "stroke"))
                (dex-invoke-virtual canvas "~Canvas;" "drawLine" "(FFFF~Paint;)V"
                  (dex-iget (java-field "rect") "~RectF;" "left" "F")
                  (dex-invoke-virtual (java-field "rect") "~RectF;" "centerY" "()F")
                  (dex-iget (java-field "rect") "~RectF;" "right" "F")
                  (dex-invoke-virtual (java-field "rect") "~RectF;" "centerY" "()F") (java-field "stroke")))
              (return-from break-1)
              case-5
              (let ((outer (dex-div-float
                             (dex-invoke-static "~Math;" "min" "(FF)F"
                               (dex-invoke-virtual (java-field "rect") "~RectF;" "width" "()F")
                               (dex-invoke-virtual (java-field "rect") "~RectF;" "height" "()F"))
                             (dex-int-to-float 2))))
                (let ((inner (dex-div-float outer (dex-int-to-float 3))))
                  (dex-invoke-virtual (java-field "path") "~Path;" "reset" "()V")
                  (dex-invoke-virtual (java-field "path") "~Path;" "addCircle" "(FFF~Path$Direction;)V"
                    (dex-invoke-virtual (java-field "rect") "~RectF;" "centerX" "()F")
                    (dex-invoke-virtual (java-field "rect") "~RectF;" "centerY" "()F") outer
                    (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
                  (dex-invoke-virtual (java-field "path") "~Path;" "addCircle" "(FFF~Path$Direction;)V"
                    (dex-invoke-virtual (java-field "rect") "~RectF;" "centerX" "()F")
                    (dex-invoke-virtual (java-field "rect") "~RectF;" "centerY" "()F") inner
                    (dex-sget-object "~Path$Direction;" "CCW" "~Path$Direction;"))
                  (when (dex-if-nez has-fill)
                    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" (java-field "path")
                      (java-field "fill")))
                  (when (dex-if-nez (java-field "stroke"))
                    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" (java-field "path")
                      (java-field "stroke")))
                  (return-from break-1)))
              case-6
              (if (dex-if-nez (java-field "radii"))
                (progn
                  (dex-invoke-virtual (java-field "path") "~Path;" "reset" "()V")
                  (dex-invoke-virtual (java-field "path") "~Path;" "addRoundRect"
                    "(~RectF;[F~Path$Direction;)V" (java-field "rect") (java-field "radii")
                    (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
                  (when (dex-if-nez has-fill)
                    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" (java-field "path")
                      (java-field "fill")))
                  (when (dex-if-nez (java-field "stroke"))
                    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" (java-field "path")
                      (java-field "stroke"))))
                (if (dex-if-gtz (dex-cmpl-float (java-field "radius") (dex-int-to-float 0)))
                  (let ((r (dex-invoke-static "~Math;" "min" "(FF)F" (java-field "radius")
                             (dex-div-float
                               (dex-invoke-static "~Math;" "min" "(FF)F"
                                 (dex-invoke-virtual (java-field "rect") "~RectF;" "width" "()F")
                                 (dex-invoke-virtual (java-field "rect") "~RectF;" "height" "()F"))
                               (dex-int-to-float 2)))))
                    (when (dex-if-nez has-fill)
                      (dex-invoke-virtual canvas "~Canvas;" "drawRoundRect" "(~RectF;FF~Paint;)V"
                        (java-field "rect") r r (java-field "fill")))
                    (when (dex-if-nez (java-field "stroke"))
                      (dex-invoke-virtual canvas "~Canvas;" "drawRoundRect" "(~RectF;FF~Paint;)V"
                        (java-field "rect") r r (java-field "stroke"))))
                  (progn
                    (when (dex-if-nez has-fill)
                      (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(~RectF;~Paint;)V" (java-field "rect")
                        (java-field "fill")))
                    (when (dex-if-nez (java-field "stroke"))
                      (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(~RectF;~Paint;)V" (java-field "rect")
                        (java-field "stroke"))))))))))))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (java-set-field "alpha" alpha)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-set-field "filter" color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getColorFilter" "filter")
  (:method "getOpacity" "()I" () (:public) (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
  (:get "getIntrinsicWidth" "width")
  (:get "getIntrinsicHeight" "height")
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (let ((b (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (if (dex-if-eq (java-field "shape") (java-sget "OVAL"))
        (dex-invoke-virtual outline "~Outline;" "setOval" "(~Rect;)V" b)
        (dex-invoke-virtual outline "~Outline;" "setRoundRect" "(~Rect;F)V" b
          (if (dex-if-eqz (java-field "radii")) (java-field "radius") (dex-int-to-float 0))))
      (dex-invoke-virtual outline "~Outline;" "setAlpha" "(F)V"
        (dex-div-float (dex-int-to-float (java-field "alpha")) (dex-const-float #x437F0000)))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "SHAPE_ATTRS" (java-array "[I" 16843162))
    (java-sput "SOLID_ATTRS" (java-array "[I" 16843173))
    (java-sput "STROKE_ATTRS" (java-array "[I" 16843097 16843173 16843306 16843307))
    (java-sput "CORNERS_ATTRS" (java-array "[I" 16843176 16843177 16843178 16843179 16843180))
    (java-sput "PADDING_ATTRS" (java-array "[I" 16843181 16843182 16843183 16843184))
    (java-sput "SIZE_ATTRS" (java-array "[I" 16843097 16843093))
    (java-sput "GRADIENT_ATTRS"
      (java-array "[I" 16843165 16843275 16843166 16843168 16843169 16843170 16843171 16843172))))
(java-class "~GradientDrawable$Orientation;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~GradientDrawable;")
  (:enums "TOP_BOTTOM" "TR_BL" "RIGHT_LEFT" "BR_TL" "BOTTOM_TOP" "BL_TR" "LEFT_RIGHT" "TL_BR")
  (:field "$VALUES" "[~GradientDrawable$Orientation;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "TOP_BOTTOM"
      :self (java-new :self "(~String;I)V" (dex-const-string "TOP_BOTTOM") 0))
    (dex-sput-object :self "TR_BL" :self (java-new :self "(~String;I)V" (dex-const-string "TR_BL") 1))
    (dex-sput-object :self "RIGHT_LEFT"
      :self (java-new :self "(~String;I)V" (dex-const-string "RIGHT_LEFT") 2))
    (dex-sput-object :self "BR_TL" :self (java-new :self "(~String;I)V" (dex-const-string "BR_TL") 3))
    (dex-sput-object :self "BOTTOM_TOP"
      :self (java-new :self "(~String;I)V" (dex-const-string "BOTTOM_TOP") 4))
    (dex-sput-object :self "BL_TR" :self (java-new :self "(~String;I)V" (dex-const-string "BL_TR") 5))
    (dex-sput-object :self "LEFT_RIGHT"
      :self (java-new :self "(~String;I)V" (dex-const-string "LEFT_RIGHT") 6))
    (dex-sput-object :self "TL_BR" :self (java-new :self "(~String;I)V" (dex-const-string "TL_BR") 7))
    (let ((%values (dex-new-array "[~GradientDrawable$Orientation;" 8)))
      (dex-aput-object %values 0 (dex-sget-object :self "TOP_BOTTOM" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "TR_BL" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "RIGHT_LEFT" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "BR_TL" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "BOTTOM_TOP" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "BL_TR" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "LEFT_RIGHT" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "TL_BR" :self))
      (java-sput "$VALUES" %values))))
(java-class "~GradientDrawable$1;"
  (:super "~Drawable$Copy;" :source t)
  (:field "this$0" "~GradientDrawable;" (:final :synthetic))
  (:method "<init>" "(~GradientDrawable;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Drawable$Copy;" "<init>" "()V"))
  (:method "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" (res theme) (:public)
    (let ((d (java-new "~GradientDrawable;" "(~GradientDrawable$Orientation;[I)V"
               (dex-iget-object (java-field "this$0") "~GradientDrawable;" "orientation"
                 "~GradientDrawable$Orientation;")
               (if (dex-if-nez (dex-iget-object (java-field "this$0") "~GradientDrawable;" "colors" "[I"))
                 (dex-check-cast "[I" (dex-invoke-virtual
                                        (dex-iget-object (java-field "this$0") "~GradientDrawable;" "colors"
                                          "[I") "[I" "clone" "()~Object;"))
                 0))))
      (dex-iput d "~GradientDrawable;" "shape" "I"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "shape" "I"))
      (dex-iput d "~GradientDrawable;" "gradientType" "I"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "gradientType" "I"))
      (dex-iput d "~GradientDrawable;" "width" "I"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "width" "I"))
      (dex-iput d "~GradientDrawable;" "height" "I"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "height" "I"))
      (dex-iput-object d "~GradientDrawable;" "solid" "~ColorStateList;"
        (dex-iget-object (java-field "this$0") "~GradientDrawable;" "solid" "~ColorStateList;"))
      (dex-iput d "~GradientDrawable;" "radius" "F"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "radius" "F"))
      (dex-iput-object d "~GradientDrawable;" "radii" "[F"
        (if (dex-if-nez (dex-iget-object (java-field "this$0") "~GradientDrawable;" "radii" "[F"))
          (dex-check-cast "[F" (dex-invoke-virtual
                                 (dex-iget-object (java-field "this$0") "~GradientDrawable;" "radii" "[F")
                                 "[F" "clone" "()~Object;"))
          0))
      (dex-iput d "~GradientDrawable;" "gradientRadius" "F"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "gradientRadius" "F"))
      (dex-iput d "~GradientDrawable;" "centerX" "F"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "centerX" "F"))
      (dex-iput d "~GradientDrawable;" "centerY" "F"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "centerY" "F"))
      (dex-iput-object d "~GradientDrawable;" "offsets" "[F"
        (if (dex-if-nez (dex-iget-object (java-field "this$0") "~GradientDrawable;" "offsets" "[F"))
          (dex-check-cast "[F" (dex-invoke-virtual
                                 (dex-iget-object (java-field "this$0") "~GradientDrawable;" "offsets" "[F")
                                 "[F" "clone" "()~Object;"))
          0))
      (dex-iput-object d "~GradientDrawable;" "padding" "~Rect;"
        (if (dex-if-nez (dex-iget-object (java-field "this$0") "~GradientDrawable;" "padding" "~Rect;"))
          (java-new "~Rect;" "(~Rect;)V"
            (dex-iget-object (java-field "this$0") "~GradientDrawable;" "padding" "~Rect;"))
          0))
      (dex-iput-object d "~GradientDrawable;" "strokeColors" "~ColorStateList;"
        (dex-iget-object (java-field "this$0") "~GradientDrawable;" "strokeColors" "~ColorStateList;"))
      (when (dex-if-nez (dex-iget-object (java-field "this$0") "~GradientDrawable;" "stroke" "~Paint;"))
        (dex-iput-object d "~GradientDrawable;" "stroke" "~Paint;"
          (java-new "~Paint;" "(~Paint;)V"
            (dex-iget-object (java-field "this$0") "~GradientDrawable;" "stroke" "~Paint;"))))
      (dex-iput d "~GradientDrawable;" "alpha" "I"
        (dex-iget (java-field "this$0") "~GradientDrawable;" "alpha" "I"))
      (java-return d))))
(java-class "~Icon;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("TYPE_BITMAP" 1) ("TYPE_RESOURCE" 2) ("TYPE_DATA" 3) ("TYPE_URI" 4) ("TYPE_ADAPTIVE_BITMAP" 5)
    ("TYPE_URI_ADAPTIVE_BITMAP" 6))
  (:field "type" "I" (:private :final))
  (:field "bitmap" "~Bitmap;" (:private))
  (:fields "~String;" (:private) "resPackage" "uri")
  (:field "resId" "I" (:private))
  (:field "data" "[B" (:private))
  (:fields "I" (:private) "dataOffset" "dataLength")
  (:field "tint" "~ColorStateList;" (:private))
  (:field "tintMode" "~PorterDuff$Mode;" (:private))
  (:method "<init>" "(I)V" (type) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "tintMode" (dex-sget-object "~PorterDuff$Mode;" "SRC_IN" "~PorterDuff$Mode;"))
    (java-set-field "type" type))
  (:method "createWithBitmap" "(~Bitmap;)~Icon;" (bits) (:public :static)
    (let ((i (java-new :self "(I)V" (java-sget "TYPE_BITMAP"))))
      (dex-iput-object i :self "bitmap" "~Bitmap;" bits)
      (java-return i)))
  (:method "createWithAdaptiveBitmap" "(~Bitmap;)~Icon;" (bits) (:public :static)
    (let ((i (java-new :self "(I)V" (java-sget "TYPE_ADAPTIVE_BITMAP"))))
      (dex-iput-object i :self "bitmap" "~Bitmap;" bits)
      (java-return i)))
  (:method "createWithResource" "(~Context;I)~Icon;" (context res-id) (:public :static)
    (java-return (dex-invoke-static :self "createWithResource" "(~String;I)~Icon;"
                   (dex-invoke-virtual context "~Context;" "getPackageName" "()~String;") res-id)))
  (:method "createWithResource" "(~String;I)~Icon;" (res-package res-id) (:public :static)
    (let ((i (java-new :self "(I)V" (java-sget "TYPE_RESOURCE"))))
      (dex-iput-object i :self "resPackage" "~String;" res-package)
      (dex-iput i :self "resId" "I" res-id)
      (java-return i)))
  (:method "createWithData" "([BII)~Icon;" (data offset length) (:public :static)
    (let ((i (java-new :self "(I)V" (java-sget "TYPE_DATA"))))
      (dex-iput-object i :self "data" "[B" data)
      (dex-iput i :self "dataOffset" "I" offset)
      (dex-iput i :self "dataLength" "I" length)
      (java-return i)))
  (:method "createWithContentUri" "(~String;)~Icon;" (uri) (:public :static)
    (let ((i (java-new :self "(I)V" (java-sget "TYPE_URI"))))
      (dex-iput-object i :self "uri" "~String;" uri)
      (java-return i)))
  (:method "createWithContentUri" "(~Uri;)~Icon;" (uri) (:public :static)
    (java-return (dex-invoke-static :self "createWithContentUri" "(~String;)~Icon;"
                   (dex-invoke-virtual uri "~Uri;" "toString" "()~String;"))))
  (:method "createWithAdaptiveBitmapContentUri" "(~Uri;)~Icon;" (uri) (:public :static)
    (let ((i (java-new :self "(I)V" (java-sget "TYPE_URI_ADAPTIVE_BITMAP"))))
      (dex-iput-object i :self "uri" "~String;" (dex-invoke-virtual uri "~Uri;" "toString" "()~String;"))
      (java-return i)))
  (:get "getType" "type")
  (:method "getResId" "()I" () (:public)
    (when (dex-if-ne (java-field "type") (java-sget "TYPE_RESOURCE"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "called getResId() on " ("~Object;" this)))))
    (java-return (java-field "resId")))
  (:method "getResPackage" "()~String;" () (:public)
    (when (dex-if-ne (java-field "type") (java-sget "TYPE_RESOURCE"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "called getResPackage() on " ("~Object;" this)))))
    (java-return (java-field "resPackage")))
  (:method "getUri" "()~Uri;" () (:public)
    (when (and
            (dex-if-ne (java-field "type") (java-sget "TYPE_URI"))
            (dex-if-ne (java-field "type") (java-sget "TYPE_URI_ADAPTIVE_BITMAP")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "called getUri() on " ("~Object;" this)))))
    (java-return (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" (java-field "uri"))))
  (:method "setTint" "(I)~Icon;" (tint) (:public)
    (java-return (java-self "setTintList" this
                   (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;" tint))))
  (:method "setTintList" "(~ColorStateList;)~Icon;" (tint-list) (:public)
    (java-set-field "tint" tint-list)
    (java-return this))
  (:method "setTintMode" "(~PorterDuff$Mode;)~Icon;" (mode) (:public)
    (java-set-field "tintMode" mode)
    (java-return this))
  (:method "loadDrawable" "(~Context;)~Drawable;" (context) (:public)
    (let ((d (block switch-1
               (let ((%switch-2 (java-field "type")))
                 (tagbody
                   (dex-sparse-switch %switch-2 ((1 5) case-3) ((2) case-4) (:default case-5))
                   case-3
                   (return-from switch-1 (java-new "~BitmapDrawable;" "(~Resources;~Bitmap;)V"
                                           (dex-invoke-virtual context "~Context;" "getResources"
                                             "()~Resources;") (java-field "bitmap")))
                   case-4
                   (return-from switch-1 (dex-invoke-virtual
                                           (dex-invoke-virtual context "~Context;" "getResources"
                                             "()~Resources;") "~Resources;" "getDrawable"
                                           "(I~Resources$Theme;)~Drawable;" (java-field "resId")
                                           (dex-invoke-virtual context "~Context;" "getTheme"
                                             "()~Resources$Theme;")))
                   case-5
                   (return-from switch-1 0))))))
      (when (and (dex-if-nez d) (dex-if-nez (java-field "tint")))
        (dex-invoke-virtual d "~Drawable;" "setTintList" "(~ColorStateList;)V" (java-field "tint")))
      (when (and (dex-if-nez d) (dex-if-nez (java-field "tint")))
        (dex-invoke-virtual d "~Drawable;" "setTintMode" "(~PorterDuff$Mode;)V" (java-field "tintMode")))
      (java-return d)))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Icon(typ=" ("I" (java-field "type")) ")")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this)))
(java-class "~InsetDrawable;"
  (:super "~DrawableWrapper;" :access (:public) :source t)
  (:fields "I" (:private) "left" "top" "right" "bottom")
  (:field "tmp" "~Rect;" (:private :final))
  (:field "INSET_ATTRS" "[I" (:private :static :final))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~DrawableWrapper;" "<init>" "(~Drawable;)V" 0)
    (java-set-field "tmp" (java-new "~Rect;" "()V")))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~DrawableWrapper;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-sget "INSET_ATTRS"))))
      (dex-try
        (let ((all (dex-float-to-int (dex-invoke-static "~DrawableXml;" "dimensionOrFraction"
                                       "(~TypedArray;IFF)F" a 1 (dex-int-to-float 0) (dex-int-to-float 0)))))
          (java-set-field "left" (dex-float-to-int (dex-invoke-static "~DrawableXml;" "dimensionOrFraction"
                                                     "(~TypedArray;IFF)F" a 2 (dex-int-to-float 0)
                                                     (dex-int-to-float all))))
          (java-set-field "right" (dex-float-to-int (dex-invoke-static "~DrawableXml;" "dimensionOrFraction"
                                                      "(~TypedArray;IFF)F" a 3 (dex-int-to-float 0)
                                                      (dex-int-to-float all))))
          (java-set-field "top" (dex-float-to-int (dex-invoke-static "~DrawableXml;" "dimensionOrFraction"
                                                    "(~TypedArray;IFF)F" a 4 (dex-int-to-float 0)
                                                    (dex-int-to-float all))))
          (java-set-field "bottom" (dex-float-to-int (dex-invoke-static "~DrawableXml;" "dimensionOrFraction"
                                                       "(~TypedArray;IFF)F" a 5 (dex-int-to-float 0)
                                                       (dex-int-to-float all))))
          (dex-invoke-virtual this :self "setDrawable" "(~Drawable;)V"
            (dex-invoke-static "~DrawableXml;" "itemDrawable"
              "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;~TypedArray;I)~Drawable;" r parser
              attrs theme a 0)))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))))
  (:method "<init>" "(~Drawable;I)V" (drawable inset) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;IIII)V" drawable inset inset inset inset))
  (:method "<init>" "(~Drawable;F)V" (drawable inset) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;I)V" drawable (dex-float-to-int inset)))
  (:method "<init>" "(~Drawable;IIII)V" (drawable inset-left inset-top inset-right inset-bottom)
      (:public :constructor)
    (dex-invoke-direct this "~DrawableWrapper;" "<init>" "(~Drawable;)V" drawable)
    (java-set-field "tmp" (java-new "~Rect;" "()V"))
    (java-set-field "left" inset-left)
    (java-set-field "top" inset-top)
    (java-set-field "right" inset-right)
    (java-set-field "bottom" inset-bottom))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (dex-invoke-super this "~DrawableWrapper;" "draw" "(~Canvas;)V" canvas))
  (:method "getDrawable" "()~Drawable;" () (:public)
    (java-return (dex-invoke-super this "~DrawableWrapper;" "getDrawable" "()~Drawable;")))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public)
    (when (dex-if-nez (dex-invoke-virtual this :self "fromResource" "()Z"))
      (java-return (dex-invoke-super this "~DrawableWrapper;" "getConstantState" "()~Drawable$ConstantState;")))
    (let ((child (java-self "getDrawable" this)))
      (let ((inner (if (dex-if-nez child)
                     (dex-invoke-virtual child "~Drawable;" "getConstantState" "()~Drawable$ConstantState;")
                     0)))
        (when (and (dex-if-nez child) (dex-if-eqz inner)) (java-return 0))
        (let ((l (java-field "left")))
          (let ((t% (java-field "top")))
            (let ((r (java-field "right")))
              (let ((b (java-field "bottom")))
                (java-return (java-new "~InsetDrawable$1;" "(~InsetDrawable;~Drawable$ConstantState;IIII)V"
                               this inner l t% r b)))))))))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (dex-invoke-virtual (java-field "tmp") "~Rect;" "set" "(IIII)V"
      (dex-add-int (dex-iget bounds "~Rect;" "left" "I") (java-field "left"))
      (dex-add-int (dex-iget bounds "~Rect;" "top" "I") (java-field "top"))
      (dex-sub-int (dex-iget bounds "~Rect;" "right" "I") (java-field "right"))
      (dex-sub-int (dex-iget bounds "~Rect;" "bottom" "I") (java-field "bottom")))
    (dex-invoke-super this "~DrawableWrapper;" "onBoundsChange" "(~Rect;)V" (java-field "tmp")))
  (:method "getPadding" "(~Rect;)Z" (padding) (:public)
    (let ((pad (dex-invoke-super this "~DrawableWrapper;" "getPadding" "(~Rect;)Z" padding)))
      (dex-iput padding "~Rect;" "left" "I"
        (dex-add-int (dex-iget padding "~Rect;" "left" "I") (java-field "left")))
      (dex-iput padding "~Rect;" "top" "I"
        (dex-add-int (dex-iget padding "~Rect;" "top" "I") (java-field "top")))
      (dex-iput padding "~Rect;" "right" "I"
        (dex-add-int (dex-iget padding "~Rect;" "right" "I") (java-field "right")))
      (dex-iput padding "~Rect;" "bottom" "I"
        (dex-add-int (dex-iget padding "~Rect;" "bottom" "I") (java-field "bottom")))
      (java-return (b2i (or
                          (dex-if-nez pad)
                          (dex-if-nez (dex-or-int
                                        (dex-or-int (dex-or-int (java-field "left") (java-field "top"))
                                          (java-field "right")) (java-field "bottom"))))))))
  (:method "getOpticalInsets" "()~Insets;" () (:public)
    (let ((i (dex-invoke-super this "~DrawableWrapper;" "getOpticalInsets" "()~Insets;")))
      (java-return (dex-invoke-static "~Insets;" "of" "(IIII)~Insets;"
                     (dex-add-int (dex-iget i "~Insets;" "left" "I") (java-field "left"))
                     (dex-add-int (dex-iget i "~Insets;" "top" "I") (java-field "top"))
                     (dex-add-int (dex-iget i "~Insets;" "right" "I") (java-field "right"))
                     (dex-add-int (dex-iget i "~Insets;" "bottom" "I") (java-field "bottom"))))))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (let ((w (dex-invoke-super this "~DrawableWrapper;" "getIntrinsicWidth" "()I")))
      (java-return (if (dex-if-ltz w)
                     -1
                     (dex-add-int (dex-add-int w (java-field "left")) (java-field "right"))))))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (let ((h (dex-invoke-super this "~DrawableWrapper;" "getIntrinsicHeight" "()I")))
      (java-return (if (dex-if-ltz h)
                     -1
                     (dex-add-int (dex-add-int h (java-field "top")) (java-field "bottom"))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "INSET_ATTRS" (java-array "[I" 16843161 16843957 16843191 16843192 16843193 16843194))))
(java-class "~InsetDrawable$1;"
  (:super "~Drawable$Copy;" :source t)
  (:field "this$0" "~InsetDrawable;" (:final :synthetic))
  (:field "val$inner" "~Drawable$ConstantState;" (:final :synthetic))
  (:fields "I" (:final :synthetic) "val$l" "val$t" "val$r" "val$b")
  (:method "<init>" "(~InsetDrawable;~Drawable$ConstantState;IIII)V" (%outer inner l t% r b) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$inner" inner)
    (java-set-field "val$l" l)
    (java-set-field "val$t" t%)
    (java-set-field "val$r" r)
    (java-set-field "val$b" b)
    (dex-invoke-direct this "~Drawable$Copy;" "<init>" "()V"))
  (:method "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" (res theme) (:public)
    (java-return (java-new "~InsetDrawable;" "(~Drawable;IIII)V"
                   (if (dex-if-nez (java-field "val$inner"))
                     (dex-invoke-virtual (java-field "val$inner") "~Drawable$ConstantState;" "newDrawable"
                       "(~Resources;~Resources$Theme;)~Drawable;" res theme)
                     0) (java-field "val$l") (java-field "val$t") (java-field "val$r") (java-field "val$b")))))
(java-class "~LayerDrawable;"
  (:super "~Drawable;" :interfaces ("~Drawable$Callback;") :access (:public) :source t)
  (:consts ("PADDING_MODE_NEST" 0) ("PADDING_MODE_STACK" 1) ("INSET_UNDEFINED" -2147483648))
  (:field "layers" "~ArrayList;" (:private :final))
  (:fields "~Rect;" (:private :final) "tmp" "container")
  (:fields "I" (:private) "alpha" "paddingMode")
  (:field "ITEM_ATTRS" "[I" (:private :static :final))
  (:method "<init>" "([~Drawable;)V" (layers) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "layers" (java-new "~ArrayList;" "()V"))
    (java-set-field "tmp" (java-new "~Rect;" "()V"))
    (java-set-field "container" (java-new "~Rect;" "()V"))
    (java-set-field "alpha" 255)
    (java-set-field "paddingMode" (java-sget "PADDING_MODE_NEST"))
    (when (dex-if-eqz layers)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "layers must be non-null"))))
    (java-for-each (d "[~Drawable;" layers) (java-self "addLayer" this d)))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "layers" (java-new "~ArrayList;" "()V"))
    (java-set-field "tmp" (java-new "~Rect;" "()V"))
    (java-set-field "container" (java-new "~Rect;" "()V"))
    (java-set-field "alpha" 255)
    (java-set-field "paddingMode" (java-sget "PADDING_MODE_NEST")))
  (:method "addLayer" "(~Drawable;)I" (dr) (:public)
    (let ((l (java-new "~LayerDrawable$Layer;" "()V")))
      (dex-iput-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;" dr)
      (when (dex-if-nez dr)
        (progn
          (dex-invoke-virtual dr "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
          (dex-invoke-virtual dr "~Drawable;" "setLayoutDirection" "(I)Z"
            (dex-invoke-virtual this :self "getLayoutDirection" "()I"))))
      (dex-invoke-virtual (java-field "layers") "~ArrayList;" "add" "(~Object;)Z" l)
      (java-self "refresh" this l)
      (java-return (dex-sub-int (dex-invoke-virtual (java-field "layers") "~ArrayList;" "size" "()I") 1))))
  (:method "layer" "(I)~LayerDrawable$Layer;" (index) (:private)
    (when (or
            (dex-if-ltz index)
            (dex-if-ge index (dex-invoke-virtual (java-field "layers") "~ArrayList;" "size" "()I")))
      (dex-throw (java-new "Ljava/lang/IndexOutOfBoundsException;" "(~String;)V"
                   (java-string "Invalid layer index " ("I" index)))))
    (java-return (dex-check-cast "~LayerDrawable$Layer;"
                   (dex-invoke-virtual (java-field "layers") "~ArrayList;" "get" "(I)~Object;" index))))
  (:method "refresh" "(~LayerDrawable$Layer;)V" (l) (:private)
    (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
      (progn
        (java-self "updateBounds" this l (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setState" "([I)Z" (dex-invoke-virtual this :self "getState" "()[I"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setLevel" "(I)Z" (dex-invoke-virtual this :self "getLevel" "()I"))))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~Drawable;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (java-self "inflateLayers" this r parser attrs theme))
  (:method "inflateLayers" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V"
      (r parser attrs theme) (:final)
    (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
      (java-loop ((dex-if-nez (dex-invoke-static "~DrawableXml;" "child" "(~XmlPullParser;I)Z" parser depth)))
        (when (not (dex-if-nez (dex-invoke-virtual
                                 (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;")
                                 "~String;" "equals" "(~Object;)Z" (dex-const-string "item"))))
          (progn
            (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)
            (return-from continue)))
        (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
                   "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                   (java-sget "ITEM_ATTRS"))))
          (dex-try
            (let ((id (dex-invoke-virtual a "~TypedArray;" "getResourceId" "(II)I" 1 -1)))
              (let ((left (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 2 0)))
                (let ((top (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 3 0)))
                  (let ((right (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 4 0)))
                    (let ((bottom (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelOffset" "(II)I" 5 0)))
                      (let ((width (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 6 -1)))
                        (let ((height (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 7
                                        -1)))
                          (let ((gravity (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 8
                                           (dex-sget "~Gravity;" "NO_GRAVITY" "I"))))
                            (let ((d (dex-invoke-static "~DrawableXml;" "itemDrawable"
                                       "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;~TypedArray;I)~Drawable;"
                                       r parser attrs theme a 0)))
                              (when (dex-if-eqz d) (return-from continue))
                              (let ((l (java-new "~LayerDrawable$Layer;" "()V")))
                                (dex-iput-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;" d)
                                (dex-iput l "~LayerDrawable$Layer;" "id" "I" id)
                                (dex-iput l "~LayerDrawable$Layer;" "left" "I" left)
                                (dex-iput l "~LayerDrawable$Layer;" "top" "I" top)
                                (dex-iput l "~LayerDrawable$Layer;" "right" "I" right)
                                (dex-iput l "~LayerDrawable$Layer;" "bottom" "I" bottom)
                                (dex-iput l "~LayerDrawable$Layer;" "width" "I" width)
                                (dex-iput l "~LayerDrawable$Layer;" "height" "I" height)
                                (dex-iput l "~LayerDrawable$Layer;" "gravity" "I" gravity)
                                (dex-invoke-virtual d "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this)
                                (dex-invoke-virtual d "~Drawable;" "setLayoutDirection" "(I)Z"
                                  (dex-invoke-virtual this :self "getLayoutDirection" "()I"))
                                (dex-invoke-virtual (java-field "layers") "~ArrayList;" "add" "(~Object;)Z" l)
                                (java-self "refresh" this l)))))))))))
            (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))))))
  (:method "getNumberOfLayers" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "layers") "~ArrayList;" "size" "()I")))
  (:method "getDrawable" "(I)~Drawable;" (index) (:public)
    (java-return (dex-iget-object (java-self "layer" this index) "~LayerDrawable$Layer;" "drawable"
                   "~Drawable;")))
  (:method "setDrawable" "(I~Drawable;)V" (index drawable) (:public)
    (let ((l (java-self "layer" this index)))
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setCallback" "(~Drawable$Callback;)V" 0))
      (dex-iput-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;" drawable)
      (when (dex-if-nez drawable)
        (dex-invoke-virtual drawable "~Drawable;" "setCallback" "(~Drawable$Callback;)V" this))
      (java-self "refresh" this l)))
  (:method "findDrawableByLayerId" "(I)~Drawable;" (id) (:public)
    (let* ((i (dex-sub-int (dex-invoke-virtual (java-field "layers") "~ArrayList;" "size" "()I") 1)))
      (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
        (when (dex-if-eq
                (dex-iget
                  (dex-check-cast "~LayerDrawable$Layer;"
                    (dex-invoke-virtual (java-field "layers") "~ArrayList;" "get" "(I)~Object;" i))
                  "~LayerDrawable$Layer;" "id" "I") id)
          (java-return (dex-iget-object
                         (dex-check-cast "~LayerDrawable$Layer;"
                           (dex-invoke-virtual (java-field "layers") "~ArrayList;" "get" "(I)~Object;" i))
                         "~LayerDrawable$Layer;" "drawable" "~Drawable;")))))
    (java-return 0))
  (:method "findIndexByLayerId" "(I)I" (id) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "layers") "~ArrayList;" "size" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-eq
                (dex-iget
                  (dex-check-cast "~LayerDrawable$Layer;"
                    (dex-invoke-virtual (java-field "layers") "~ArrayList;" "get" "(I)~Object;" i))
                  "~LayerDrawable$Layer;" "id" "I") id)
          (java-return i))))
    (java-return -1))
  (:method "setDrawableByLayerId" "(I~Drawable;)Z" (id drawable) (:public)
    (let ((i (java-self "findIndexByLayerId" this id)))
      (when (dex-if-ltz i) (java-return 0))
      (java-self "setDrawable" this i drawable)
      (java-return 1)))
  (:method "setId" "(II)V" (index id) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "id" "I" id)))
  (:method "getId" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "id" "I")))
  (:method "setLayerGravity" "(II)V" (index gravity) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "gravity" "I" gravity))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerGravity" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "gravity" "I")))
  (:method "setLayerWidth" "(II)V" (index w) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "width" "I" w))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerWidth" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "width" "I")))
  (:method "setLayerHeight" "(II)V" (index h) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "height" "I" h))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerHeight" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "height" "I")))
  (:method "setLayerSize" "(III)V" (index w h) (:public)
    (let ((l (java-self "layer" this index)))
      (dex-iput l "~LayerDrawable$Layer;" "width" "I" w)
      (dex-iput l "~LayerDrawable$Layer;" "height" "I" h)
      (java-self "refresh" this l)))
  (:method "setLayerInset" "(IIIII)V" (index l t% r b) (:public)
    (java-self "setLayerInsetInternal" this index l t% r b (java-sget "INSET_UNDEFINED")
      (java-sget "INSET_UNDEFINED")))
  (:method "setLayerInsetRelative" "(IIIII)V" (index s t% e b) (:public)
    (java-self "setLayerInsetInternal" this index 0 t% 0 b s e))
  (:method "setLayerInsetInternal" "(IIIIIII)V" (index l t% r b s e) (:private)
    (let ((layer (java-self "layer" this index)))
      (dex-iput layer "~LayerDrawable$Layer;" "left" "I" l)
      (dex-iput layer "~LayerDrawable$Layer;" "top" "I" t%)
      (dex-iput layer "~LayerDrawable$Layer;" "right" "I" r)
      (dex-iput layer "~LayerDrawable$Layer;" "bottom" "I" b)
      (dex-iput layer "~LayerDrawable$Layer;" "start" "I" s)
      (dex-iput layer "~LayerDrawable$Layer;" "end" "I" e)
      (java-self "refresh" this layer)))
  (:method "setLayerInsetLeft" "(II)V" (index l) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "left" "I" l))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerInsetLeft" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "left" "I")))
  (:method "setLayerInsetRight" "(II)V" (index r) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "right" "I" r))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerInsetRight" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "right" "I")))
  (:method "setLayerInsetTop" "(II)V" (index t%) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "top" "I" t%))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerInsetTop" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "top" "I")))
  (:method "setLayerInsetBottom" "(II)V" (index b) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "bottom" "I" b))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerInsetBottom" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "bottom" "I")))
  (:method "setLayerInsetStart" "(II)V" (index s) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "start" "I" s))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerInsetStart" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "start" "I")))
  (:method "setLayerInsetEnd" "(II)V" (index e) (:public)
    (let* ((%object-1 (java-self "layer" this index)))
      (dex-iput %object-1 "~LayerDrawable$Layer;" "end" "I" e))
    (java-self "refresh" this (java-self "layer" this index)))
  (:method "getLayerInsetEnd" "(I)I" (index) (:public)
    (java-return (dex-iget (java-self "layer" this index) "~LayerDrawable$Layer;" "end" "I")))
  (:set "setPaddingMode" "paddingMode" mode)
  (:get "getPaddingMode" "paddingMode")
  (:method "updateBounds" "(~LayerDrawable$Layer;~Rect;)V" (l bounds) (:private)
    (let ((rtl (b2i (dex-if-eq (dex-invoke-virtual this :self "getLayoutDirection" "()I") 1))))
      (let ((left (dex-iget l "~LayerDrawable$Layer;" "left" "I")))
        (let ((right (dex-iget l "~LayerDrawable$Layer;" "right" "I")))
          (when (dex-if-ne (dex-iget l "~LayerDrawable$Layer;" "start" "I") (java-sget "INSET_UNDEFINED"))
            (if (dex-if-nez rtl)
              (setq right (dex-iget l "~LayerDrawable$Layer;" "start" "I"))
              (setq left (dex-iget l "~LayerDrawable$Layer;" "start" "I"))))
          (when (dex-if-ne (dex-iget l "~LayerDrawable$Layer;" "end" "I") (java-sget "INSET_UNDEFINED"))
            (if (dex-if-nez rtl)
              (setq left (dex-iget l "~LayerDrawable$Layer;" "end" "I"))
              (setq right (dex-iget l "~LayerDrawable$Layer;" "end" "I"))))
          (dex-invoke-virtual (java-field "container") "~Rect;" "set" "(IIII)V"
            (dex-add-int (dex-iget bounds "~Rect;" "left" "I") left)
            (dex-add-int (dex-iget bounds "~Rect;" "top" "I") (dex-iget l "~LayerDrawable$Layer;" "top" "I"))
            (dex-sub-int (dex-iget bounds "~Rect;" "right" "I") right)
            (dex-sub-int (dex-iget bounds "~Rect;" "bottom" "I")
              (dex-iget l "~LayerDrawable$Layer;" "bottom" "I")))
          (let ((d (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")))
            (let ((w (if (dex-if-gez (dex-iget l "~LayerDrawable$Layer;" "width" "I"))
                       (dex-iget l "~LayerDrawable$Layer;" "width" "I")
                       (dex-invoke-virtual d "~Drawable;" "getIntrinsicWidth" "()I"))))
              (let ((h (if (dex-if-gez (dex-iget l "~LayerDrawable$Layer;" "height" "I"))
                         (dex-iget l "~LayerDrawable$Layer;" "height" "I")
                         (dex-invoke-virtual d "~Drawable;" "getIntrinsicHeight" "()I"))))
                (let ((gravity (dex-iget l "~LayerDrawable$Layer;" "gravity" "I")))
                  (when (dex-if-eq gravity (dex-sget "~Gravity;" "NO_GRAVITY" "I"))
                    (setq gravity (dex-or-int
                                    (if (dex-if-ltz (dex-iget l "~LayerDrawable$Layer;" "width" "I"))
                                      (dex-sget "~Gravity;" "FILL_HORIZONTAL" "I")
                                      (dex-sget "~Gravity;" "START" "I"))
                                    (if (dex-if-ltz (dex-iget l "~LayerDrawable$Layer;" "height" "I"))
                                      (dex-sget "~Gravity;" "FILL_VERTICAL" "I")
                                      (dex-sget "~Gravity;" "TOP" "I")))))
                  (dex-invoke-static "~Gravity;" "apply" "(III~Rect;~Rect;I)V" gravity
                    (dex-invoke-static "~Math;" "max" "(II)I" w 0)
                    (dex-invoke-static "~Math;" "max" "(II)I" h 0) (java-field "container") (java-field "tmp")
                    (dex-invoke-virtual this :self "getLayoutDirection" "()I"))
                  (dex-invoke-virtual d "~Drawable;" "setBounds" "(~Rect;)V" (java-field "tmp"))))))))))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (java-self "updateBounds" this l bounds))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "draw" "(~Canvas;)V" canvas))))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (java-set-field "alpha" alpha)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setAlpha" "(I)V" alpha))))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setColorFilter" "(~ColorFilter;)V" color-filter))))
  (:method "getOpacity" "()I" () (:public)
    (let ((op (dex-sget "~PixelFormat;" "TRANSPARENT" "I")))
      (let ((first 1))
        (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;"
                         :by dex-invoke-virtual)
          (when (dex-if-eqz (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
            (return-from continue))
          (setq op (if (dex-if-nez first)
                     (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                       "~Drawable;" "getOpacity" "()I")
                     (dex-invoke-static "~Drawable;" "resolveOpacity" "(II)I" op
                       (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                         "~Drawable;" "getOpacity" "()I"))))
          (setq first 0))
        (java-return op))))
  (:method "isStateful" "()Z" () (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (and
              (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
              (dex-if-nez (dex-invoke-virtual
                            (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
                            "isStateful" "()Z")))
        (java-return 1)))
    (java-return 0))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (let ((changed 0))
      (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
        (when (and
                (and
                  (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
                  (dex-if-nez (dex-invoke-virtual
                                (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                                "~Drawable;" "isStateful" "()Z")))
                (dex-if-nez (dex-invoke-virtual
                              (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
                              "setState" "([I)Z" state)))
          (setq changed 1)))
      (when (dex-if-nez changed)
        (java-self "onBoundsChange" this (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (java-return changed)))
  (:method "onLevelChange" "(I)Z" (level) (:protected)
    (let ((changed 0))
      (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
        (when (and
                (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
                (dex-if-nez (dex-invoke-virtual
                              (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
                              "setLevel" "(I)Z" level)))
          (setq changed 1)))
      (when (dex-if-nez changed)
        (java-self "onBoundsChange" this (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (java-return changed)))
  (:method "setVisible" "(ZZ)Z" (visible restart) (:public)
    (let ((changed (dex-invoke-super this "~Drawable;" "setVisible" "(ZZ)Z" visible restart)))
      (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
        (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
          (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
            "setVisible" "(ZZ)Z" visible restart)))
      (java-return changed)))
  (:method "jumpToCurrentState" "()V" () (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "jumpToCurrentState" "()V"))))
  (:method "setHotspot" "(FF)V" (x y) (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setHotspot" "(FF)V" x y))))
  (:method "onLayoutDirectionChanged" "(I)Z" (layout-direction) (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "setLayoutDirection" "(I)Z" layout-direction)))
    (java-self "onBoundsChange" this (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
    (java-return 1))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (let ((w -1))
      (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
        (when (dex-if-eqz (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
          (return-from continue))
        (let ((lw (if (dex-if-gez (dex-iget l "~LayerDrawable$Layer;" "width" "I"))
                    (dex-iget l "~LayerDrawable$Layer;" "width" "I")
                    (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                      "~Drawable;" "getIntrinsicWidth" "()I"))))
          (let ((start (if (dex-if-ne (dex-iget l "~LayerDrawable$Layer;" "start" "I")
                             (java-sget "INSET_UNDEFINED"))
                         (dex-iget l "~LayerDrawable$Layer;" "start" "I")
                         (dex-iget l "~LayerDrawable$Layer;" "left" "I"))))
            (let ((end (if (dex-if-ne (dex-iget l "~LayerDrawable$Layer;" "end" "I")
                             (java-sget "INSET_UNDEFINED"))
                         (dex-iget l "~LayerDrawable$Layer;" "end" "I")
                         (dex-iget l "~LayerDrawable$Layer;" "right" "I"))))
              (when (dex-if-gez lw)
                (setq w (dex-invoke-static "~Math;" "max" "(II)I" w (dex-add-int (dex-add-int lw start) end))))))))
      (java-return w)))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (let ((h -1))
      (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
        (when (dex-if-eqz (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
          (return-from continue))
        (let ((lh (if (dex-if-gez (dex-iget l "~LayerDrawable$Layer;" "height" "I"))
                    (dex-iget l "~LayerDrawable$Layer;" "height" "I")
                    (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                      "~Drawable;" "getIntrinsicHeight" "()I"))))
          (when (dex-if-gez lh)
            (setq h (dex-invoke-static "~Math;" "max" "(II)I" h
                      (dex-add-int (dex-add-int lh (dex-iget l "~LayerDrawable$Layer;" "top" "I"))
                        (dex-iget l "~LayerDrawable$Layer;" "bottom" "I")))))))
      (java-return h)))
  (:method "mutate" "()~Drawable;" () (:public)
    (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
        (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;") "~Drawable;"
          "mutate" "()~Drawable;")))
    (java-return this))
  (:method "getConstantState" "()~Drawable$ConstantState;" () (:public)
    (when (dex-if-nez (dex-invoke-virtual this :self "fromResource" "()Z"))
      (java-return (dex-invoke-super this "~Drawable;" "getConstantState" "()~Drawable$ConstantState;")))
    (let ((copy (java-new "~ArrayList;" "()V")))
      (let ((states (java-new "~ArrayList;" "()V")))
        (java-for-each (l "~ArrayList;" (java-field "layers") :as "~LayerDrawable$Layer;"
                         :by dex-invoke-virtual)
          (let ((cs (if (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
                      (dex-invoke-virtual (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                        "~Drawable;" "getConstantState" "()~Drawable$ConstantState;")
                      0)))
            (when (and
                    (dex-if-nez (dex-iget-object l "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
                    (dex-if-eqz cs))
              (java-return 0))
            (dex-invoke-virtual copy "~ArrayList;" "add" "(~Object;)Z" l)
            (dex-invoke-virtual states "~ArrayList;" "add" "(~Object;)Z" cs)))
        (let ((mode (java-field "paddingMode")))
          (java-return (java-new "~LayerDrawable$1;" "(~LayerDrawable;I~ArrayList;~ArrayList;)V" this mode
                         copy states))))))
  (:method "newEmpty" "()~LayerDrawable;" () () (java-return (java-new :self "()V")))
  (:method "copyStateFrom" "(~LayerDrawable;)V" (from) ())
  (:method "invalidateDrawable" "(~Drawable;)V" (who) (:public)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "scheduleDrawable" "(~Drawable;~Runnable;J)V" (who what when) (:public)
    (dex-invoke-virtual this :self "scheduleSelf" "(~Runnable;J)V" what when))
  (:method "unscheduleDrawable" "(~Drawable;~Runnable;)V" (who what) (:public)
    (dex-invoke-virtual this :self "unscheduleSelf" "(~Runnable;)V" what))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "ITEM_ATTRS" (java-array "[I" 16843161 16842960 16843181 16843182 16843183 16843184 16843097
                              16843093 16842927))))
(java-class "~LayerDrawable$Layer;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~LayerDrawable;")
  (:field "drawable" "~Drawable;")
  (:field "id" "I")
  (:field "gravity" "I")
  (:field "width" "I")
  (:field "height" "I")
  (:field "left" "I")
  (:field "top" "I")
  (:field "right" "I")
  (:field "bottom" "I")
  (:field "start" "I")
  (:field "end" "I")
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "id" -1)
    (java-set-field "gravity" (dex-sget "~Gravity;" "NO_GRAVITY" "I"))
    (java-set-field "width" -1)
    (java-set-field "height" -1)
    (java-set-field "start" (dex-sget "~LayerDrawable;" "INSET_UNDEFINED" "I"))
    (java-set-field "end" (dex-sget "~LayerDrawable;" "INSET_UNDEFINED" "I"))))
(java-class "~LayerDrawable$1;"
  (:super "~Drawable$Copy;" :source t)
  (:field "this$0" "~LayerDrawable;" (:final :synthetic))
  (:field "val$mode" "I" (:final :synthetic))
  (:fields "~ArrayList;" (:final :synthetic) "val$copy" "val$states")
  (:method "<init>" "(~LayerDrawable;I~ArrayList;~ArrayList;)V" (%outer mode copy states) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$mode" mode)
    (java-set-field "val$copy" copy)
    (java-set-field "val$states" states)
    (dex-invoke-direct this "~Drawable$Copy;" "<init>" "()V"))
  (:method "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" (res theme) (:public)
    (let ((d (dex-invoke-virtual (java-field "this$0") "~LayerDrawable;" "newEmpty" "()~LayerDrawable;")))
      (dex-iput d "~LayerDrawable;" "paddingMode" "I" (java-field "val$mode"))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "val$copy") "~ArrayList;" "size" "()I"))
                    (setq i (dex-add-int i 1)))
          (let ((from (dex-check-cast "~LayerDrawable$Layer;"
                        (dex-invoke-virtual (java-field "val$copy") "~ArrayList;" "get" "(I)~Object;" i))))
            (let ((to (java-new "~LayerDrawable$Layer;" "()V")))
              (dex-iput-object to "~LayerDrawable$Layer;" "drawable" "~Drawable;"
                (if (dex-if-nez (dex-check-cast "~Drawable$ConstantState;"
                                  (dex-invoke-virtual (java-field "val$states") "~ArrayList;" "get"
                                    "(I)~Object;" i)))
                  (dex-invoke-virtual
                    (dex-check-cast "~Drawable$ConstantState;"
                      (dex-invoke-virtual (java-field "val$states") "~ArrayList;" "get" "(I)~Object;" i))
                    "~Drawable$ConstantState;" "newDrawable" "(~Resources;~Resources$Theme;)~Drawable;" res
                    theme)
                  0))
              (dex-iput to "~LayerDrawable$Layer;" "id" "I" (dex-iget from "~LayerDrawable$Layer;" "id" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "gravity" "I"
                (dex-iget from "~LayerDrawable$Layer;" "gravity" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "width" "I"
                (dex-iget from "~LayerDrawable$Layer;" "width" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "height" "I"
                (dex-iget from "~LayerDrawable$Layer;" "height" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "left" "I"
                (dex-iget from "~LayerDrawable$Layer;" "left" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "top" "I" (dex-iget from "~LayerDrawable$Layer;" "top" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "right" "I"
                (dex-iget from "~LayerDrawable$Layer;" "right" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "bottom" "I"
                (dex-iget from "~LayerDrawable$Layer;" "bottom" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "start" "I"
                (dex-iget from "~LayerDrawable$Layer;" "start" "I"))
              (dex-iput to "~LayerDrawable$Layer;" "end" "I" (dex-iget from "~LayerDrawable$Layer;" "end" "I"))
              (when (dex-if-nez (dex-iget-object to "~LayerDrawable$Layer;" "drawable" "~Drawable;"))
                (dex-invoke-virtual (dex-iget-object to "~LayerDrawable$Layer;" "drawable" "~Drawable;")
                  "~Drawable;" "setCallback" "(~Drawable$Callback;)V" d))
              (dex-invoke-virtual (dex-iget-object d "~LayerDrawable;" "layers" "~ArrayList;") "~ArrayList;"
                "add" "(~Object;)Z" to)))))
      (dex-invoke-virtual d "~LayerDrawable;" "copyStateFrom" "(~LayerDrawable;)V" (java-field "this$0"))
      (java-return d))))
(java-class "~NinePatchDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:field "patch" "~NinePatch;" (:private :final))
  (:field "padding" "~Rect;" (:private :final))
  (:field "paint" "~Paint;" (:private :final))
  (:method "<init>" "(~Bitmap;[B~Rect;~String;)V" (bitmap chunk padding src-name) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Resources;~Bitmap;[B~Rect;~String;)V" 0 bitmap chunk padding
      src-name))
  (:method "<init>" "(~Resources;~Bitmap;[B~Rect;~String;)V" (res bitmap chunk padding src-name)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~NinePatch;~Rect;)V"
      (java-new "~NinePatch;" "(~Bitmap;[B~String;)V" bitmap chunk src-name) padding))
  (:method "<init>" "(~NinePatch;)V" (patch) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~NinePatch;~Rect;)V" patch 0))
  (:method "<init>" "(~Resources;~NinePatch;)V" (res patch) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~NinePatch;~Rect;)V" patch 0))
  (:method "<init>" "(~NinePatch;~Rect;)V" (patch padding) (:private :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "FILTER_BITMAP_FLAG" "I")))
    (java-set-field "patch" patch)
    (java-set-field "padding" (if (dex-if-nez padding) (java-new "~Rect;" "(~Rect;)V" padding) 0)))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawPatch" "(~NinePatch;~Rect;~Paint;)V" (java-field "patch")
      (dex-invoke-virtual this :self "getBounds" "()~Rect;") (java-field "paint")))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setAlpha" "(I)V" alpha)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:delegate "getAlpha" "()I" () "paint")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
      color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:delegate "getColorFilter" "()~ColorFilter;" () "paint")
  (:get "getPaint" "paint")
  (:method "getOpacity" "()I" () (:public)
    (java-return (if (or
                       (dex-if-nez (dex-invoke-virtual
                                     (dex-invoke-virtual (java-field "patch") "~NinePatch;" "getBitmap"
                                       "()~Bitmap;") "~Bitmap;" "hasAlpha" "()Z"))
                       (dex-if-lt (dex-invoke-virtual (java-field "paint") "~Paint;" "getAlpha" "()I") 255))
                   (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")
                   (dex-sget "~PixelFormat;" "OPAQUE" "I"))))
  (:method "getIntrinsicWidth" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "patch") "~NinePatch;" "getWidth" "()I")))
  (:method "getIntrinsicHeight" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "patch") "~NinePatch;" "getHeight" "()I")))
  (:method "getPadding" "(~Rect;)Z" (out) (:public)
    (when (dex-if-eqz (java-field "padding"))
      (java-return (dex-invoke-super this "~Drawable;" "getPadding" "(~Rect;)Z" out)))
    (dex-invoke-virtual out "~Rect;" "set" "(~Rect;)V" (java-field "padding"))
    (java-return (b2i (dex-if-nez (dex-or-int
                                    (dex-or-int
                                      (dex-or-int (dex-iget (java-field "padding") "~Rect;" "left" "I")
                                        (dex-iget (java-field "padding") "~Rect;" "top" "I"))
                                      (dex-iget (java-field "padding") "~Rect;" "right" "I"))
                                    (dex-iget (java-field "padding") "~Rect;" "bottom" "I")))))))
(java-class "~PaintDrawable;"
  (:super "~ShapeDrawable;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "<init>" "(I)V" (color) (:public :constructor)
    (dex-invoke-direct this "~ShapeDrawable;" "<init>" "()V")
    (dex-invoke-virtual (dex-invoke-virtual this :self "getPaint" "()~Paint;") "~Paint;" "setColor" "(I)V"
      color))
  (:method "setCornerRadius" "(F)V" (radius) (:public)
    (let ((radii 0))
      (when (dex-if-gtz (dex-cmpl-float radius (dex-int-to-float 0)))
        (progn
          (setq radii (dex-new-array "[F" 8))
          (dex-invoke-static "~Arrays;" "fill" "([FF)V" radii radius)))
      (java-self "setCornerRadii" this radii)))
  (:method "setCornerRadii" "([F)V" (radii) (:public)
    (if (dex-if-eqz radii)
      (when (dex-if-nez (dex-invoke-virtual this :self "getShape" "()~Shape;"))
        (dex-invoke-virtual this :self "setShape" "(~Shape;)V" 0))
      (dex-invoke-virtual this :self "setShape" "(~Shape;)V"
        (java-new "~RoundRectShape;" "([F~RectF;[F)V" radii 0 0)))
    (dex-invoke-virtual this :self "invalidateSelf" "()V")))
(java-class "~RippleDrawable;"
  (:super "~LayerDrawable;" :access (:public) :source t)
  (:const "RADIUS_AUTO" -1)
  (:field "MASK_ID" "I" (:private :static :final) 16908334)
  (:field "PRESSED" "I" (:private :static :final) 16842919)
  (:field "FOCUSED" "I" (:private :static :final) 16842908)
  (:field "HOVERED" "I" (:private :static :final) 16843623)
  (:field "ENABLED" "I" (:private :static :final) 16842910)
  (:field "color" "~ColorStateList;" (:private))
  (:field "paint" "~Paint;" (:private :final))
  (:fields "F" (:private) "hotspotX" "hotspotY")
  (:fields "Z" (:private) "hotspot" "active")
  (:fields "I" (:private) "radius" "rippleAlpha")
  (:field "RIPPLE_ATTRS" "[I" (:private :static :final))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~LayerDrawable;" "<init>" "([~Drawable;)V" (dex-new-array "[~Drawable;" 0))
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "radius" (java-sget "RADIUS_AUTO"))
    (java-set-field "rippleAlpha" 255))
  (:method "newEmpty" "()~LayerDrawable;" () () (java-return (java-new :self "()V")))
  (:method "copyStateFrom" "(~LayerDrawable;)V" (from) ()
    (let ((r (dex-check-cast :self from)))
      (java-set-field "color" (dex-iget-object r :self "color" "~ColorStateList;"))
      (java-set-field "radius" (dex-iget r :self "radius" "I"))))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-sget "RIPPLE_ATTRS"))))
      (dex-try
        (let ((c (dex-invoke-virtual a "~TypedArray;" "getColorStateList" "(I)~ColorStateList;" 0)))
          (when (dex-if-nez c) (java-set-field "color" c))
          (java-set-field "radius" (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 1
                                     (java-field "radius"))))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
      (dex-invoke-super this "~LayerDrawable;" "inflate"
        "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)))
  (:method "<init>" "(~ColorStateList;~Drawable;~Drawable;)V" (color content mask) (:public :constructor)
    (dex-invoke-direct this "~LayerDrawable;" "<init>" "([~Drawable;)V"
      (if (dex-if-nez content) (java-array "[~Drawable;" content) (dex-new-array "[~Drawable;" 0)))
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "radius" (java-sget "RADIUS_AUTO"))
    (java-set-field "rippleAlpha" 255)
    (java-set-field "color" color)
    (when (dex-if-nez mask)
      (dex-invoke-virtual this :self "setId" "(II)V"
        (dex-invoke-virtual this :self "addLayer" "(~Drawable;)I" mask) (java-sget "MASK_ID"))))
  (:method "setColor" "(~ColorStateList;)V" (color) (:public)
    (java-set-field "color" color)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "setRadius" "(I)V" (radius) (:public)
    (java-set-field "radius" radius)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getRadius" "radius")
  (:method "getDirtyBounds" "()~Rect;" () (:public)
    (java-return (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
  (:method "isStateful" "()Z" () (:public) (java-return 1))
  (:method "setHotspot" "(FF)V" (x y) (:public)
    (dex-invoke-super this "~LayerDrawable;" "setHotspot" "(FF)V" x y)
    (java-set-field "hotspot" 1)
    (java-set-field "hotspotX" x)
    (java-set-field "hotspotY" y)
    (when (dex-if-nez (java-field "active")) (dex-invoke-virtual this :self "invalidateSelf" "()V")))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (let ((changed (dex-invoke-super this "~LayerDrawable;" "onStateChange" "([I)Z" state)))
      (let ((pressed 0))
        (let ((enabled 0))
          (java-for-each (s "[I" state)
            (when (or
                    (or (dex-if-eq s (java-sget "PRESSED")) (dex-if-eq s (java-sget "FOCUSED")))
                    (dex-if-eq s (java-sget "HOVERED")))
              (setq pressed 1))
            (when (dex-if-eq s (java-sget "ENABLED")) (setq enabled 1)))
          (let ((now (b2i (and (dex-if-nez pressed) (dex-if-nez enabled)))))
            (when (dex-if-eq now (java-field "active")) (java-return changed))
            (java-set-field "active" now)
            (dex-invoke-virtual this :self "invalidateSelf" "()V")
            (java-return 1))))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let* ((i 0) (n (dex-invoke-virtual this :self "getNumberOfLayers" "()I")))
      (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
        (let ((d (dex-invoke-virtual this :self "getDrawable" "(I)~Drawable;" i)))
          (when (and
                  (dex-if-nez d)
                  (dex-if-ne (dex-invoke-virtual this :self "getId" "(I)I" i) (java-sget "MASK_ID")))
            (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas)))))
    (when (or (not (dex-if-nez (java-field "active"))) (dex-if-eqz (java-field "color"))) (java-return))
    (let ((b (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (let ((c (dex-invoke-virtual (java-field "color") "~ColorStateList;" "getColorForState" "([II)I"
                 (dex-invoke-virtual this :self "getState" "()[I")
                 (dex-invoke-virtual (java-field "color") "~ColorStateList;" "getDefaultColor" "()I"))))
        (dex-invoke-virtual (java-field "paint") "~Paint;" "setColor" "(I)V" c)
        (dex-invoke-virtual (java-field "paint") "~Paint;" "setAlpha" "(I)V"
          (dex-div-int (dex-mul-int (dex-ushr-int c 24) (java-field "rippleAlpha")) 255))
        (let ((x (if (dex-if-nez (java-field "hotspot"))
                   (java-field "hotspotX")
                   (dex-invoke-virtual b "~Rect;" "exactCenterX" "()F"))))
          (let ((y (if (dex-if-nez (java-field "hotspot"))
                     (java-field "hotspotY")
                     (dex-invoke-virtual b "~Rect;" "exactCenterY" "()F"))))
            (let ((r (if (dex-if-ne (java-field "radius") (java-sget "RADIUS_AUTO"))
                       (dex-int-to-float (java-field "radius"))
                       (dex-double-to-float (dex-invoke-static "~Math;" "hypot" "(DD)D"
                                              (dex-float-to-double (dex-invoke-static "~Math;" "max" "(FF)F"
                                                                     (dex-sub-float x (dex-int-to-float (dex-iget
                                                                                                          b
                                                                                                          "~Rect;"
                                                                                                          "left"
                                                                                                          "I")))
                                                                     (dex-sub-float
                                                                       (dex-int-to-float (dex-iget b "~Rect;"
                                                                                           "right" "I")) x)))
                                              (dex-float-to-double (dex-invoke-static "~Math;" "max" "(FF)F"
                                                                     (dex-sub-float y (dex-int-to-float (dex-iget
                                                                                                          b
                                                                                                          "~Rect;"
                                                                                                          "top"
                                                                                                          "I")))
                                                                     (dex-sub-float
                                                                       (dex-int-to-float (dex-iget b "~Rect;"
                                                                                           "bottom" "I")) y))))))))
              (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
                (dex-invoke-virtual canvas "~Canvas;" "clipRect" "(~Rect;)Z" b)
                (dex-invoke-virtual canvas "~Canvas;" "drawCircle" "(FFF~Paint;)V" x y r (java-field "paint"))
                (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save))))))))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (dex-invoke-super this "~LayerDrawable;" "setAlpha" "(I)V" alpha)
    (java-set-field "rippleAlpha" alpha)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (dex-invoke-super this "~LayerDrawable;" "setColorFilter" "(~ColorFilter;)V" color-filter)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
      color-filter))
  (:method "getOpacity" "()I" () (:public) (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "RIPPLE_ATTRS" (java-array "[I" 16843173 16843176))))
(java-class "~RotateDrawable;"
  (:super "~DrawableWrapper;" :access (:public) :source t)
  (:field "MAX_LEVEL" "I" (:private :static :final) 10000)
  (:fields "F" (:private) "fromDegrees" "toDegrees" "currentDegrees" "pivotX" "pivotY")
  (:fields "Z" (:private) "pivotXRelative" "pivotYRelative")
  (:field "ROTATE_ATTRS" "[I" (:private :static :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~DrawableWrapper;" "<init>" "(~Drawable;)V" 0)
    (java-set-field "toDegrees" (dex-int-to-float 360))
    (java-set-field "pivotX" (dex-const-float #x3F000000))
    (java-set-field "pivotY" (dex-const-float #x3F000000))
    (java-set-field "pivotXRelative" 1)
    (java-set-field "pivotYRelative" 1))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~DrawableWrapper;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-sget "ROTATE_ATTRS"))))
      (dex-try
        (progn
          (java-set-field "fromDegrees"
            (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 1 (dex-int-to-float 0)))
          (java-set-field "toDegrees"
            (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 2 (dex-int-to-float 360)))
          (java-set-field "currentDegrees" (java-field "fromDegrees"))
          (let ((v (dex-invoke-virtual a "~TypedArray;" "peekValue" "(I)~TypedValue;" 3)))
            (when (dex-if-nez v)
              (progn
                (java-set-field "pivotXRelative"
                  (b2i (dex-if-eq (dex-iget v "~TypedValue;" "type" "I")
                         (dex-sget "~TypedValue;" "TYPE_FRACTION" "I"))))
                (java-set-field "pivotX" (if (dex-if-nez (java-field "pivotXRelative"))
                                           (dex-invoke-virtual v "~TypedValue;" "getFraction" "(FF)F"
                                             (dex-int-to-float 1) (dex-int-to-float 1))
                                           (dex-invoke-virtual v "~TypedValue;" "getFloat" "()F")))))
            (setq v (dex-invoke-virtual a "~TypedArray;" "peekValue" "(I)~TypedValue;" 4))
            (when (dex-if-nez v)
              (progn
                (java-set-field "pivotYRelative"
                  (b2i (dex-if-eq (dex-iget v "~TypedValue;" "type" "I")
                         (dex-sget "~TypedValue;" "TYPE_FRACTION" "I"))))
                (java-set-field "pivotY" (if (dex-if-nez (java-field "pivotYRelative"))
                                           (dex-invoke-virtual v "~TypedValue;" "getFraction" "(FF)F"
                                             (dex-int-to-float 1) (dex-int-to-float 1))
                                           (dex-invoke-virtual v "~TypedValue;" "getFloat" "()F")))))
            (dex-invoke-virtual this :self "setDrawable" "(~Drawable;)V"
              (dex-invoke-static "~DrawableXml;" "itemDrawable"
                "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;~TypedArray;I)~Drawable;" r parser
                attrs theme a 0))))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((d (dex-invoke-virtual this :self "getDrawable" "()~Drawable;")))
      (when (dex-if-eqz d) (java-return))
      (let ((b (dex-invoke-virtual d "~Drawable;" "getBounds" "()~Rect;")))
        (let ((px (if (dex-if-nez (java-field "pivotXRelative"))
                    (dex-mul-float (dex-int-to-float (dex-invoke-virtual b "~Rect;" "width" "()I"))
                      (java-field "pivotX"))
                    (java-field "pivotX"))))
          (let ((py (if (dex-if-nez (java-field "pivotYRelative"))
                      (dex-mul-float (dex-int-to-float (dex-invoke-virtual b "~Rect;" "height" "()I"))
                        (java-field "pivotY"))
                      (java-field "pivotY"))))
            (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
              (dex-invoke-virtual canvas "~Canvas;" "rotate" "(FFF)V" (java-field "currentDegrees")
                (dex-add-float px (dex-int-to-float (dex-iget b "~Rect;" "left" "I")))
                (dex-add-float py (dex-int-to-float (dex-iget b "~Rect;" "top" "I"))))
              (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas)
              (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save)))))))
  (:method "onLevelChange" "(I)Z" (level) (:protected)
    (dex-invoke-super this "~DrawableWrapper;" "onLevelChange" "(I)Z" level)
    (java-set-field "currentDegrees"
      (dex-add-float (java-field "fromDegrees")
        (dex-div-float
          (dex-mul-float (dex-sub-float (java-field "toDegrees") (java-field "fromDegrees"))
            (dex-int-to-float level)) (dex-int-to-float (java-sget "MAX_LEVEL")))))
    (dex-invoke-virtual this :self "invalidateSelf" "()V")
    (java-return 1))
  (:method "setFromDegrees" "(F)V" (from-degrees) (:public)
    (java-set-field "fromDegrees" from-degrees)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getFromDegrees" "fromDegrees")
  (:method "setToDegrees" "(F)V" (to-degrees) (:public)
    (java-set-field "toDegrees" to-degrees)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getToDegrees" "toDegrees")
  (:method "setPivotX" "(F)V" (pivot-x) (:public)
    (java-set-field "pivotX" pivot-x)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getPivotX" "pivotX")
  (:method "setPivotY" "(F)V" (pivot-y) (:public)
    (java-set-field "pivotY" pivot-y)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getPivotY" "pivotY")
  (:method "setPivotXRelative" "(Z)V" (relative) (:public)
    (java-set-field "pivotXRelative" relative)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "isPivotXRelative" "pivotXRelative")
  (:method "setPivotYRelative" "(Z)V" (relative) (:public)
    (java-set-field "pivotYRelative" relative)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "isPivotYRelative" "pivotYRelative")
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "ROTATE_ATTRS" (java-array "[I" 16843161 16843187 16843188 16843189 16843190))))
(java-class "~ScaleDrawable;"
  (:super "~DrawableWrapper;" :access (:public) :source t)
  (:field "MAX_LEVEL" "I" (:private :static :final) 10000)
  (:field "gravity" "I" (:private :final))
  (:fields "F" (:private :final) "scaleWidth" "scaleHeight")
  (:field "tmp" "~Rect;" (:private :final))
  (:method "<init>" "(~Drawable;IFF)V" (drawable gravity scale-width scale-height) (:public :constructor)
    (dex-invoke-direct this "~DrawableWrapper;" "<init>" "(~Drawable;)V" drawable)
    (java-set-field "tmp" (java-new "~Rect;" "()V"))
    (java-set-field "gravity" gravity)
    (java-set-field "scaleWidth" scale-width)
    (java-set-field "scaleHeight" scale-height))
  (:method "getDrawable" "()~Drawable;" () (:public)
    (java-return (dex-invoke-super this "~DrawableWrapper;" "getDrawable" "()~Drawable;")))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (when (and
            (dex-if-nez (java-self "getDrawable" this))
            (dex-if-nez (dex-invoke-virtual this :self "getLevel" "()I")))
      (dex-invoke-virtual (java-self "getDrawable" this) "~Drawable;" "draw" "(~Canvas;)V" canvas)))
  (:method "getOpacity" "()I" () (:public)
    (let ((dr (java-self "getDrawable" this)))
      (when (or (dex-if-eqz dr) (dex-if-eqz (dex-invoke-virtual this :self "getLevel" "()I")))
        (java-return (dex-sget "~PixelFormat;" "TRANSPARENT" "I")))
      (java-return (if (and
                         (dex-if-eq (dex-invoke-virtual dr "~Drawable;" "getOpacity" "()I")
                           (dex-sget "~PixelFormat;" "OPAQUE" "I"))
                         (dex-if-lt (dex-invoke-virtual this :self "getLevel" "()I") (java-sget "MAX_LEVEL")))
                     (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")
                     (dex-invoke-virtual dr "~Drawable;" "getOpacity" "()I")))))
  (:method "onLevelChange" "(I)Z" (level) (:protected)
    (dex-invoke-super this "~DrawableWrapper;" "onLevelChange" "(I)Z" level)
    (java-self "onBoundsChange" this (dex-invoke-virtual this :self "getBounds" "()~Rect;"))
    (dex-invoke-virtual this :self "invalidateSelf" "()V")
    (java-return 1))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (let ((level (dex-invoke-virtual this :self "getLevel" "()I")))
      (let ((w (dex-invoke-virtual bounds "~Rect;" "width" "()I")))
        (let ((h (dex-invoke-virtual bounds "~Rect;" "height" "()I")))
          (when (dex-if-gtz (dex-cmpl-float (java-field "scaleWidth") (dex-int-to-float 0)))
            (setq w (dex-sub-int w (dex-float-to-int (dex-div-float
                                                       (dex-mul-float
                                                         (dex-int-to-float (dex-mul-int w (dex-sub-int
                                                                                            (java-sget
                                                                                              "MAX_LEVEL")
                                                                                            level)))
                                                         (java-field "scaleWidth"))
                                                       (dex-int-to-float (java-sget "MAX_LEVEL")))))))
          (when (dex-if-gtz (dex-cmpl-float (java-field "scaleHeight") (dex-int-to-float 0)))
            (setq h (dex-sub-int h (dex-float-to-int (dex-div-float
                                                       (dex-mul-float
                                                         (dex-int-to-float (dex-mul-int h (dex-sub-int
                                                                                            (java-sget
                                                                                              "MAX_LEVEL")
                                                                                            level)))
                                                         (java-field "scaleHeight"))
                                                       (dex-int-to-float (java-sget "MAX_LEVEL")))))))
          (dex-invoke-static "~Gravity;" "apply" "(III~Rect;~Rect;I)V" (java-field "gravity") w h bounds
            (java-field "tmp") (dex-invoke-virtual this :self "getLayoutDirection" "()I"))
          (dex-invoke-super this "~DrawableWrapper;" "onBoundsChange" "(~Rect;)V" (java-field "tmp")))))))
(java-class "~ShapeDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:field "paint" "~Paint;" (:private :final))
  (:field "shape" "~Shape;" (:private))
  (:fields "I" (:private) "alpha" "width" "height")
  (:field "padding" "~Rect;" (:private))
  (:field "shaderFactory" "~ShapeDrawable$ShaderFactory;" (:private))
  (:method "<init>" "()V" () (:public :constructor) (dex-invoke-direct this :self "<init>" "(~Shape;)V" 0))
  (:method "<init>" "(~Shape;)V" (s) (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "paint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "alpha" 255)
    (java-set-field "width" -1)
    (java-set-field "height" -1)
    (java-set-field "shape" s)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setColor" "(I)V" -16777216))
  (:get "getShape" "shape")
  (:method "setShape" "(~Shape;)V" (s) (:public)
    (java-set-field "shape" s)
    (when (dex-if-nez s)
      (dex-invoke-virtual s "~Shape;" "resize" "(FF)V"
        (dex-int-to-float (dex-invoke-virtual (dex-invoke-virtual this :self "getBounds" "()~Rect;") "~Rect;"
                            "width" "()I"))
        (dex-int-to-float (dex-invoke-virtual (dex-invoke-virtual this :self "getBounds" "()~Rect;") "~Rect;"
                            "height" "()I"))))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getPaint" "paint")
  (:get "getShaderFactory" "shaderFactory")
  (:set "setShaderFactory" "shaderFactory" factory)
  (:method "setPadding" "(IIII)V" (left top right bottom) (:public)
    (java-set-field "padding"
      (if (dex-if-eqz (dex-or-int (dex-or-int (dex-or-int left top) right) bottom))
        0
        (java-new "~Rect;" "(IIII)V" left top right bottom))))
  (:method "setPadding" "(~Rect;)V" (padding) (:public)
    (java-set-field "padding" (if (dex-if-eqz padding) 0 (java-new "~Rect;" "(~Rect;)V" padding))))
  (:method "getPadding" "(~Rect;)Z" (out) (:public)
    (when (dex-if-eqz (java-field "padding"))
      (java-return (dex-invoke-super this "~Drawable;" "getPadding" "(~Rect;)Z" out)))
    (dex-invoke-virtual out "~Rect;" "set" "(~Rect;)V" (java-field "padding"))
    (java-return 1))
  (:method "setIntrinsicWidth" "(I)V" (width) (:public)
    (java-set-field "width" width)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "setIntrinsicHeight" "(I)V" (height) (:public)
    (java-set-field "height" height)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getIntrinsicWidth" "width")
  (:get "getIntrinsicHeight" "height")
  (:method "onDraw" "(~Shape;~Canvas;~Paint;)V" (shape canvas paint) (:protected)
    (dex-invoke-virtual shape "~Shape;" "draw" "(~Canvas;~Paint;)V" canvas paint))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((r (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (let ((old (dex-invoke-virtual (java-field "paint") "~Paint;" "getAlpha" "()I")))
        (dex-invoke-virtual (java-field "paint") "~Paint;" "setAlpha" "(I)V"
          (dex-shr-int
            (dex-mul-int old (dex-add-int (java-field "alpha") (dex-shr-int (java-field "alpha") 7))) 8))
        (when (or
                (dex-if-nez (dex-invoke-virtual (java-field "paint") "~Paint;" "getAlpha" "()I"))
                (dex-if-nez (dex-invoke-virtual (java-field "paint") "~Paint;" "getXfermode" "()~Xfermode;")))
          (if (dex-if-eqz (java-field "shape"))
            (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(~Rect;~Paint;)V" r (java-field "paint"))
            (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
              (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
                (dex-int-to-float (dex-iget r "~Rect;" "left" "I"))
                (dex-int-to-float (dex-iget r "~Rect;" "top" "I")))
              (java-self "onDraw" this (java-field "shape") canvas (java-field "paint"))
              (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save))))
        (dex-invoke-virtual (java-field "paint") "~Paint;" "setAlpha" "(I)V" old))))
  (:method "onBoundsChange" "(~Rect;)V" (bounds) (:protected)
    (when (dex-if-nez (java-field "shape"))
      (dex-invoke-virtual (java-field "shape") "~Shape;" "resize" "(FF)V"
        (dex-int-to-float (dex-invoke-virtual bounds "~Rect;" "width" "()I"))
        (dex-int-to-float (dex-invoke-virtual bounds "~Rect;" "height" "()I"))))
    (when (dex-if-nez (java-field "shaderFactory"))
      (dex-invoke-virtual (java-field "paint") "~Paint;" "setShader" "(~Shader;)~Shader;"
        (dex-invoke-virtual (java-field "shaderFactory") "~ShapeDrawable$ShaderFactory;" "resize"
          "(II)~Shader;" (dex-invoke-virtual bounds "~Rect;" "width" "()I")
          (dex-invoke-virtual bounds "~Rect;" "height" "()I"))))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (java-set-field "alpha" alpha)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (dex-invoke-virtual (java-field "paint") "~Paint;" "setColorFilter" "(~ColorFilter;)~ColorFilter;"
      color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:delegate "getColorFilter" "()~ColorFilter;" () "paint")
  (:method "getOpacity" "()I" () (:public)
    (when (dex-if-eqz (java-field "shape"))
      (let ((a (dex-div-int
                 (dex-mul-int (dex-invoke-virtual (java-field "paint") "~Paint;" "getAlpha" "()I")
                   (java-field "alpha")) 255)))
        (java-return (if (dex-if-eqz a)
                       (dex-sget "~PixelFormat;" "TRANSPARENT" "I")
                       (if (dex-if-eq a 255)
                         (dex-sget "~PixelFormat;" "OPAQUE" "I")
                         (dex-sget "~PixelFormat;" "TRANSLUCENT" "I"))))))
    (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (when (dex-if-eqz (java-field "shape"))
      (progn (dex-invoke-super this "~Drawable;" "getOutline" "(~Outline;)V" outline) (java-return)))
    (dex-invoke-virtual (java-field "shape") "~Shape;" "getOutline" "(~Outline;)V" outline)
    (dex-invoke-virtual outline "~Outline;" "offset" "(II)V"
      (dex-iget (dex-invoke-virtual this :self "getBounds" "()~Rect;") "~Rect;" "left" "I")
      (dex-iget (dex-invoke-virtual this :self "getBounds" "()~Rect;") "~Rect;" "top" "I"))
    (dex-invoke-virtual outline "~Outline;" "setAlpha" "(F)V"
      (dex-div-float (dex-int-to-float (java-field "alpha")) (dex-const-float #x437F0000)))))
(java-class "~ShapeDrawable$ShaderFactory;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~ShapeDrawable;")
  (:super-init "()V" ())
  (:method "resize" "(II)~Shader;" (width height) (:public :abstract)))
(java-class "~StateListDrawable;"
  (:super "~DrawableContainer;" :access (:public) :source t)
  (:field "state" "~StateListDrawable$StateListState;" (:private :final))
  (:field "ITEM_ATTRS" "[I" (:private :static :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~StateListDrawable$StateListState;~Resources;)V" 0 0))
  (:method "<init>" "(~StateListDrawable$StateListState;~Resources;)V" (orig res) (:private :constructor)
    (dex-invoke-direct this "~DrawableContainer;" "<init>" "()V")
    (java-set-field "state" (java-new "~StateListDrawable$StateListState;"
                              "(~StateListDrawable$StateListState;~StateListDrawable;~Resources;)V" orig this
                              res))
    (dex-invoke-virtual this :self "setConstantState" "(~DrawableContainer$DrawableContainerState;)V"
      (java-field "state"))
    (java-self "onStateChange" this (dex-invoke-virtual this :self "getState" "()[I")))
  (:method "addState" "([I~Drawable;)V" (state-set drawable) (:public)
    (when (dex-if-eqz drawable) (java-return))
    (dex-invoke-virtual (java-field "state") "~StateListDrawable$StateListState;" "add" "([I~Drawable;)I"
      state-set drawable)
    (java-self "onStateChange" this (dex-invoke-virtual this :self "getState" "()[I")))
  (:method "isStateful" "()Z" () (:public) (java-return 1))
  (:method "onStateChange" "([I)Z" (state-set) (:protected)
    (let ((changed (dex-invoke-super this "~DrawableContainer;" "onStateChange" "([I)Z" state-set)))
      (let ((idx (dex-invoke-virtual (java-field "state") "~StateListDrawable$StateListState;" "indexOf"
                   "([I)I" state-set)))
        (when (dex-if-ltz idx)
          (setq idx (dex-invoke-virtual (java-field "state") "~StateListDrawable$StateListState;" "indexOf"
                      "([I)I" (dex-sget-object "~StateSet;" "WILD_CARD" "[I"))))
        (java-return (b2i (or
                            (dex-if-nez (dex-invoke-virtual this :self "selectDrawable" "(I)Z" idx))
                            (dex-if-nez changed)))))))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~DrawableContainer;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
      (java-loop ((dex-if-nez (dex-invoke-static "~DrawableXml;" "child" "(~XmlPullParser;I)Z" parser depth)))
        (when (not (dex-if-nez (dex-invoke-virtual
                                 (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;")
                                 "~String;" "equals" "(~Object;)Z" (dex-const-string "item"))))
          (progn (java-self "inflateChild" this r parser attrs theme) (return-from continue)))
        (let ((states (dex-invoke-static "~DrawableXml;" "stateSet" "(~AttributeSet;)[I" attrs)))
          (let ((id (dex-invoke-interface attrs "~AttributeSet;" "getAttributeResourceValue"
                      "(~String;~String;I)I" (dex-sget-object "~DrawableXml;" "ANDROID" "~String;")
                      (dex-const-string "id") 0)))
            (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
                       "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                       (java-sget "ITEM_ATTRS"))))
              (let ((d 0))
                (dex-try
                  (setq d (dex-invoke-static "~DrawableXml;" "itemDrawable"
                            "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;~TypedArray;I)~Drawable;"
                            r parser attrs theme a 0))
                  (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
                (when (dex-if-nez d) (java-self "addItem" this states d id)))))))
      (java-self "onStateChange" this (dex-invoke-virtual this :self "getState" "()[I"))))
  (:method "addItem" "([I~Drawable;I)V" (states d id) () (java-self "addState" this states d))
  (:method "inflateChild" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V"
      (r parser attrs theme) ()
    (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser))
  (:method "getStateCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "state") "~StateListDrawable$StateListState;" "getChildCount"
                   "()I")))
  (:method "getStateSet" "(I)[I" (index) (:public)
    (java-return (dex-aget-object
                   (dex-iget-object (java-field "state") "~StateListDrawable$StateListState;" "stateSets"
                     "[[I") index)))
  (:method "getStateDrawable" "(I)~Drawable;" (index) (:public)
    (java-return (dex-invoke-virtual (java-field "state") "~StateListDrawable$StateListState;" "getChild"
                   "(I)~Drawable;" index)))
  (:method "findStateDrawableIndex" "([I)I" (state-set) (:public)
    (java-return (dex-invoke-virtual (java-field "state") "~StateListDrawable$StateListState;" "indexOf"
                   "([I)I" state-set)))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "ITEM_ATTRS" (java-array "[I" 16843161))))
(java-class "~StateListDrawable$StateListState;"
  (:super "~DrawableContainer$DrawableContainerState;" :access (:static :final) :source t
    :outer "~StateListDrawable;")
  (:field "stateSets" "[[I")
  (:method "<init>" "(~StateListDrawable$StateListState;~StateListDrawable;~Resources;)V" (orig owner res)
      (:constructor)
    (dex-invoke-direct this "~DrawableContainer$DrawableContainerState;" "<init>"
      "(~DrawableContainer$DrawableContainerState;~DrawableContainer;~Resources;)V" orig owner res)
    (java-set-field "stateSets"
      (if (dex-if-nez orig)
        (dex-check-cast "[[I" (dex-invoke-virtual (dex-iget-object orig :self "stateSets" "[[I") "[[I" "clone"
                                "()~Object;"))
        (dex-new-array "[[I" (dex-invoke-virtual this :self "getCapacity" "()I")))))
  (:method "add" "([I~Drawable;)I" (state-set drawable) ()
    (let ((pos (dex-invoke-virtual this :self "addChild" "(~Drawable;)I" drawable)))
      (when (dex-if-ge pos (dex-array-length (java-field "stateSets")))
        (java-set-field "stateSets"
          (dex-check-cast "[[I" (dex-invoke-static "~Arrays;" "copyOf" "([~Object;I)[~Object;"
                                  (java-field "stateSets") (dex-invoke-virtual this :self "getCapacity" "()I")))))
      (let* ((%array-1 (java-field "stateSets")) (%index-2 pos))
        (dex-aput-object %array-1 %index-2 state-set))
      (java-return pos)))
  (:method "indexOf" "([I)I" (state-set) ()
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual this :self "getChildCount" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-nez (dex-invoke-static "~StateSet;" "stateSetMatches" "([I[I)Z"
                            (dex-aget-object (java-field "stateSets") i) state-set))
          (java-return i))))
    (java-return -1))
  (:method "newDrawable" "()~Drawable;" () (:public)
    (java-return (java-new "~StateListDrawable;" "(~StateListDrawable$StateListState;~Resources;)V" this 0)))
  (:method "newDrawable" "(~Resources;)~Drawable;" (res) (:public)
    (java-return (java-new "~StateListDrawable;" "(~StateListDrawable$StateListState;~Resources;)V" this res))))
(java-class "~TransitionDrawable;"
  (:super "~LayerDrawable;" :interfaces ("~Drawable$Callback;") :access (:public) :source t)
  (:field "IDLE" "I" (:private :static :final) 0)
  (:field "STARTING" "I" (:private :static :final) 1)
  (:field "RUNNING" "I" (:private :static :final) 2)
  (:fields "I" (:private) "transition" "from" "to" "duration" "originalDuration" "alpha")
  (:field "startTime" "J" (:private))
  (:fields "Z" (:private) "reverse" "crossFade")
  (:method "<init>" "([~Drawable;)V" (layers) (:public :constructor)
    (dex-invoke-direct this "~LayerDrawable;" "<init>" "([~Drawable;)V" layers)
    (java-set-field "transition" (java-sget "IDLE"))
    (when (dex-if-lt (dex-array-length layers) 2)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "A TransitionDrawable needs at least two layers")))))
  (:method "startTransition" "(I)V" (duration-millis) (:public)
    (java-set-field "from" 0)
    (java-set-field "to" 255)
    (java-set-field "alpha" 0)
    (java-set-field "duration"
      (let ((%value-1 duration-millis)) (java-set-field "originalDuration" %value-1) %value-1))
    (java-set-field "reverse" 0)
    (java-set-field "transition" (java-sget "STARTING"))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "resetTransition" "()V" () (:public)
    (java-set-field "alpha" 0)
    (java-set-field "transition" (java-sget "IDLE"))
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "reverseTransition" "(I)V" (duration) (:public)
    (let ((time (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")))
      (when (dex-if-gtz (dex-cmp-long (dex-sub-long time (java-field "startTime"))
                          (dex-int-to-long (java-field "originalDuration"))))
        (progn
          (if (dex-if-eqz (java-field "to"))
            (progn
              (java-set-field "from" 0)
              (java-set-field "to" 255)
              (java-set-field "alpha" 0)
              (java-set-field "reverse" 0))
            (progn
              (java-set-field "from" 255)
              (java-set-field "to" 0)
              (java-set-field "alpha" 255)
              (java-set-field "reverse" 1)))
          (java-set-field "duration"
            (let ((%value-1 duration)) (java-set-field "originalDuration" %value-1) %value-1))
          (java-set-field "transition" (java-sget "STARTING"))
          (dex-invoke-virtual this :self "invalidateSelf" "()V")
          (java-return)))
      (java-set-field "reverse" (b2i (not (dex-if-nez (java-field "reverse")))))
      (java-set-field "from" (java-field "alpha"))
      (java-set-field "to" (if (dex-if-nez (java-field "reverse")) 0 255))
      (java-set-field "duration"
        (dex-long-to-int (if (dex-if-nez (java-field "reverse"))
                           (dex-sub-long time (java-field "startTime"))
                           (dex-sub-long (dex-int-to-long (java-field "originalDuration"))
                             (dex-sub-long time (java-field "startTime"))))))
      (java-set-field "transition" (java-sget "STARTING"))))
  (:set "setCrossFadeEnabled" "crossFade" enabled)
  (:get "isCrossFadeEnabled" "crossFade")
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((done 1))
      (if (dex-if-eq (java-field "transition") (java-sget "STARTING"))
        (progn
          (java-set-field "startTime" (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J"))
          (setq done 0)
          (java-set-field "transition" (java-sget "RUNNING")))
        (when (and
                (dex-if-eq (java-field "transition") (java-sget "RUNNING"))
                (dex-if-gez (dex-cmp-long (java-field "startTime") (dex-int-to-long 0))))
          (let ((t% (if (dex-if-gtz (java-field "duration"))
                      (dex-div-float
                        (dex-long-to-float (dex-sub-long
                                             (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")
                                             (java-field "startTime")))
                        (dex-int-to-float (java-field "duration")))
                      (dex-int-to-float 1))))
            (setq done (b2i (dex-if-gez (dex-cmpl-float t% (dex-int-to-float 1)))))
            (setq t% (dex-invoke-static "~Math;" "min" "(FF)F" t% (dex-int-to-float 1)))
            (java-set-field "alpha" (dex-float-to-int (dex-add-float (dex-int-to-float (java-field "from"))
                                                        (dex-mul-float
                                                          (dex-int-to-float (dex-sub-int (java-field "to")
                                                                              (java-field "from"))) t%)))))))
      (let ((d (dex-invoke-virtual this :self "getDrawable" "(I)~Drawable;" 0)))
        (when (and (dex-if-nez done) (dex-if-eqz (java-field "alpha")))
          (progn (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas) (java-return)))
        (when (dex-if-nez (java-field "crossFade"))
          (dex-invoke-virtual d "~Drawable;" "setAlpha" "(I)V" (dex-sub-int 255 (java-field "alpha"))))
        (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas)
        (when (dex-if-nez (java-field "crossFade")) (dex-invoke-virtual d "~Drawable;" "setAlpha" "(I)V" 255))
        (when (dex-if-gtz (java-field "alpha"))
          (progn
            (setq d (dex-invoke-virtual this :self "getDrawable" "(I)~Drawable;" 1))
            (dex-invoke-virtual d "~Drawable;" "setAlpha" "(I)V" (java-field "alpha"))
            (dex-invoke-virtual d "~Drawable;" "draw" "(~Canvas;)V" canvas)
            (dex-invoke-virtual d "~Drawable;" "setAlpha" "(I)V" 255)))
        (when (not (dex-if-nez done)) (dex-invoke-virtual this :self "invalidateSelf" "()V"))))))
(java-class "~VectorDrawable;"
  (:super "~Drawable;" :access (:public) :source t)
  (:fields "[I" (:private :static :final) "VECTOR_ATTRS" "GROUP_ATTRS" "PATH_ATTRS")
  (:field "P_NAME" "I" (:private :static :final) 0)
  (:field "P_DATA" "I" (:private :static :final) 1)
  (:field "P_FILL" "I" (:private :static :final) 2)
  (:field "P_STROKE" "I" (:private :static :final) 3)
  (:field "P_STROKE_WIDTH" "I" (:private :static :final) 4)
  (:field "P_TRIM_START" "I" (:private :static :final) 5)
  (:field "P_TRIM_END" "I" (:private :static :final) 6)
  (:field "P_TRIM_OFFSET" "I" (:private :static :final) 7)
  (:field "P_CAP" "I" (:private :static :final) 8)
  (:field "P_JOIN" "I" (:private :static :final) 9)
  (:field "P_MITER" "I" (:private :static :final) 10)
  (:field "P_STROKE_ALPHA" "I" (:private :static :final) 11)
  (:field "P_FILL_ALPHA" "I" (:private :static :final) 12)
  (:field "P_FILL_TYPE" "I" (:private :static :final) 13)
  (:field "CLIP_ATTRS" "[I" (:private :static :final))
  (:fields "I" (:private) "width" "height")
  (:fields "F" (:private) "viewportWidth" "viewportHeight" "rootAlpha")
  (:field "autoMirrored" "Z" (:private))
  (:field "root" "~VectorDrawable$Group;" (:private :final))
  (:field "targets" "~HashMap;" (:final))
  (:field "filter" "~ColorFilter;" (:private))
  (:field "tint" "~ColorStateList;" (:private))
  (:field "tintMode" "~PorterDuff$Mode;" (:private))
  (:field "tintFilter" "~PorterDuffColorFilter;" (:private))
  (:fields "~Paint;" (:private :final) "fillPaint" "strokePaint")
  (:fields "[I" (:private :static :final) "GRADIENT_ATTRS" "GRADIENT_ITEM_ATTRS")
  (:field "alpha" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Drawable;" "<init>" "()V")
    (java-set-field "width" -1)
    (java-set-field "height" -1)
    (java-set-field "rootAlpha" (dex-int-to-float 1))
    (java-set-field "root" (java-new "~VectorDrawable$Group;" "()V"))
    (java-set-field "targets" (java-new "~HashMap;" "()V"))
    (java-set-field "tintMode" (dex-sget-object "~PorterDuff$Mode;" "SRC_IN" "~PorterDuff$Mode;"))
    (java-set-field "fillPaint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "strokePaint" (java-new "~Paint;" "(I)V" (dex-sget "~Paint;" "ANTI_ALIAS_FLAG" "I")))
    (java-set-field "alpha" 255)
    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setStyle" "(~Paint$Style;)V"
      (dex-sget-object "~Paint$Style;" "STROKE" "~Paint$Style;")))
  (:method "inflate" "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" (r parser attrs theme)
      (:public)
    (dex-invoke-super this "~Drawable;" "inflate"
      "(~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V" r parser attrs theme)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-sget "VECTOR_ATTRS"))))
      (dex-try
        (progn
          (java-set-field "width" (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 0 -1))
          (java-set-field "height" (dex-invoke-virtual a "~TypedArray;" "getDimensionPixelSize" "(II)I" 1 -1))
          (java-set-field "viewportWidth"
            (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 2 (dex-int-to-float 0)))
          (java-set-field "viewportHeight"
            (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 3 (dex-int-to-float 0)))
          (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 4))
            (java-set-field "tint" (dex-invoke-virtual a "~TypedArray;" "getColorStateList"
                                     "(I)~ColorStateList;" 4)))
          (java-set-field "rootAlpha"
            (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 5 (dex-int-to-float 1)))
          (java-set-field "autoMirrored" (dex-invoke-virtual a "~TypedArray;" "getBoolean" "(IZ)Z" 6 0)))
        (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
      (when (or
              (dex-if-lez (dex-cmpg-float (java-field "viewportWidth") (dex-int-to-float 0)))
              (dex-if-lez (dex-cmpg-float (java-field "viewportHeight") (dex-int-to-float 0))))
        (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                     (java-string
                       ("~String;" (dex-invoke-interface parser "~XmlPullParser;" "getPositionDescription"
                                     "()~String;"))
                       "<vector> tag requires viewportWidth and viewportHeight > 0"))))
      (when (or (dex-if-lez (java-field "width")) (dex-if-lez (java-field "height")))
        (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                     (java-string
                       ("~String;" (dex-invoke-interface parser "~XmlPullParser;" "getPositionDescription"
                                     "()~String;")) "<vector> tag requires width and height > 0"))))
      (java-self "inflateGroup" this (java-field "root") r parser attrs theme)
      (java-self "updateTint" this)
      (dex-invoke-direct this :self "updateColors" "([I)Z" (dex-invoke-virtual this :self "getState" "()[I"))))
  (:method "inflateGroup" "(~VectorDrawable$Group;~Resources;~XmlPullParser;~AttributeSet;~Resources$Theme;)V"
      (g r parser attrs theme) (:private)
    (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
      (java-loop ((dex-if-nez (dex-invoke-static "~DrawableXml;" "child" "(~XmlPullParser;I)Z" parser depth)))
        (block break-3
          (let ((%switch-4 (dex-invoke-interface parser "~XmlPullParser;" "getName" "()~String;")))
            (tagbody
              (dex-string-switch %switch-4 (("group") case-5) (("path") case-6) (("clip-path") case-7)
                (:default case-8))
              case-5
              (let ((child (java-new "~VectorDrawable$Group;" "()V")))
                (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
                           "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                           (java-sget "GROUP_ATTRS"))))
                  (dex-try
                    (progn
                      (dex-iput-object child "~VectorDrawable$Group;" "name" "~String;"
                        (dex-invoke-virtual a "~TypedArray;" "getString" "(I)~String;" 0))
                      (dex-iput child "~VectorDrawable$Group;" "rotation" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 1 (dex-int-to-float 0)))
                      (dex-iput child "~VectorDrawable$Group;" "pivotX" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 2 (dex-int-to-float 0)))
                      (dex-iput child "~VectorDrawable$Group;" "pivotY" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 3 (dex-int-to-float 0)))
                      (dex-iput child "~VectorDrawable$Group;" "scaleX" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 4 (dex-int-to-float 1)))
                      (dex-iput child "~VectorDrawable$Group;" "scaleY" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 5 (dex-int-to-float 1)))
                      (dex-iput child "~VectorDrawable$Group;" "translateX" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 6 (dex-int-to-float 0)))
                      (dex-iput child "~VectorDrawable$Group;" "translateY" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 7 (dex-int-to-float 0))))
                    (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
                  (when (dex-if-nez (dex-iget-object child "~VectorDrawable$Group;" "name" "~String;"))
                    (dex-invoke-virtual (java-field "targets") "~HashMap;" "put" "(~Object;~Object;)~Object;"
                      (dex-iget-object child "~VectorDrawable$Group;" "name" "~String;") child))
                  (dex-invoke-virtual (dex-iget-object g "~VectorDrawable$Group;" "children" "~ArrayList;")
                    "~ArrayList;" "add" "(~Object;)Z" child)
                  (java-self "inflateGroup" this child r parser attrs theme)))
              (return-from break-3)
              case-6
              (let ((p (java-self "inflatePath" this r attrs theme)))
                (dex-invoke-virtual (dex-iget-object g "~VectorDrawable$Group;" "children" "~ArrayList;")
                  "~ArrayList;" "add" "(~Object;)Z" p)
                (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser))
              (return-from break-3)
              case-7
              (let ((p-2 (java-new "~VectorDrawable$VPath;" "()V")))
                (dex-iput-boolean p-2 "~VectorDrawable$VPath;" "clip" "Z" 1)
                (let ((a-2 (dex-invoke-static "~DrawableXml;" "obtain"
                             "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                             (java-sget "CLIP_ATTRS"))))
                  (dex-try
                    (progn
                      (dex-iput-object p-2 "~VectorDrawable$VPath;" "name" "~String;"
                        (dex-invoke-virtual a-2 "~TypedArray;" "getString" "(I)~String;" 0))
                      (let ((data (dex-invoke-virtual a-2 "~TypedArray;" "getString" "(I)~String;" 1)))
                        (when (dex-if-nez data)
                          (java-static "parsePath" data
                            (dex-iget-object p-2 "~VectorDrawable$VPath;" "path" "~Path;")))))
                    (:finally (dex-invoke-virtual a-2 "~TypedArray;" "recycle" "()V")))
                  (when (dex-if-nez (dex-iget-object p-2 "~VectorDrawable$VPath;" "name" "~String;"))
                    (dex-invoke-virtual (java-field "targets") "~HashMap;" "put" "(~Object;~Object;)~Object;"
                      (dex-iget-object p-2 "~VectorDrawable$VPath;" "name" "~String;") p-2))
                  (dex-invoke-virtual (dex-iget-object g "~VectorDrawable$Group;" "children" "~ArrayList;")
                    "~ArrayList;" "add" "(~Object;)Z" p-2)
                  (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)))
              (return-from break-3)
              case-8
              (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser)
              (return-from break-3)))))))
  (:method "inflatePath" "(~Resources;~AttributeSet;~Resources$Theme;)~VectorDrawable$VPath;" (r attrs theme)
      (:private)
    :form
    (let ((s 0) (s-2 0))
      (block method
        (let ((p (java-new "~VectorDrawable$VPath;" "()V")))
          (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
                     "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
                     (java-sget "PATH_ATTRS"))))
            (dex-try
              (progn
                (dex-iput-object p "~VectorDrawable$VPath;" "name" "~String;"
                  (dex-invoke-virtual a "~TypedArray;" "getString" "(I)~String;" (java-sget "P_NAME")))
                (let ((data (dex-invoke-virtual a "~TypedArray;" "getString" "(I)~String;"
                              (java-sget "P_DATA"))))
                  (when (dex-if-nez data)
                    (java-static "parsePath" data (dex-iget-object p "~VectorDrawable$VPath;" "path" "~Path;")))
                  (let ((fill (java-static "color" r theme a (java-sget "P_FILL"))))
                    (if (java-instance s "~Shader;" fill)
                      (dex-iput-object p "~VectorDrawable$VPath;" "fillShader" "~Shader;" s)
                      (dex-iput-object p "~VectorDrawable$VPath;" "fillColors" "~ColorStateList;"
                        (dex-check-cast "~ColorStateList;" fill)))
                    (let ((stroke (java-static "color" r theme a (java-sget "P_STROKE"))))
                      (if (java-instance s-2 "~Shader;" stroke)
                        (dex-iput-object p "~VectorDrawable$VPath;" "strokeShader" "~Shader;" s-2)
                        (dex-iput-object p "~VectorDrawable$VPath;" "strokeColors" "~ColorStateList;"
                          (dex-check-cast "~ColorStateList;" stroke)))
                      (dex-iput p "~VectorDrawable$VPath;" "strokeWidth" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_STROKE_WIDTH")
                          (dex-int-to-float 0)))
                      (dex-iput p "~VectorDrawable$VPath;" "trimStart" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_TRIM_START")
                          (dex-int-to-float 0)))
                      (dex-iput p "~VectorDrawable$VPath;" "trimEnd" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_TRIM_END")
                          (dex-int-to-float 1)))
                      (dex-iput p "~VectorDrawable$VPath;" "trimOffset" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_TRIM_OFFSET")
                          (dex-int-to-float 0)))
                      (dex-iput-object p "~VectorDrawable$VPath;" "cap" "~Paint$Cap;"
                        (block switch-1
                          (let ((%switch-2 (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I"
                                             (java-sget "P_CAP") 0)))
                            (tagbody
                              (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) (:default case-5))
                              case-3
                              (return-from switch-1 (dex-sget-object "~Paint$Cap;" "ROUND" "~Paint$Cap;"))
                              case-4
                              (return-from switch-1 (dex-sget-object "~Paint$Cap;" "SQUARE" "~Paint$Cap;"))
                              case-5
                              (return-from switch-1 (dex-sget-object "~Paint$Cap;" "BUTT" "~Paint$Cap;"))))))
                      (dex-iput-object p "~VectorDrawable$VPath;" "join" "~Paint$Join;"
                        (block switch-6
                          (let ((%switch-7 (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I"
                                             (java-sget "P_JOIN") 0)))
                            (tagbody
                              (dex-sparse-switch %switch-7 ((1) case-8) ((2) case-9) (:default case-10))
                              case-8
                              (return-from switch-6 (dex-sget-object "~Paint$Join;" "ROUND" "~Paint$Join;"))
                              case-9
                              (return-from switch-6 (dex-sget-object "~Paint$Join;" "BEVEL" "~Paint$Join;"))
                              case-10
                              (return-from switch-6 (dex-sget-object "~Paint$Join;" "MITER" "~Paint$Join;"))))))
                      (dex-iput p "~VectorDrawable$VPath;" "miter" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_MITER")
                          (dex-int-to-float 4)))
                      (dex-iput p "~VectorDrawable$VPath;" "strokeAlpha" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_STROKE_ALPHA")
                          (dex-int-to-float 1)))
                      (dex-iput p "~VectorDrawable$VPath;" "fillAlpha" "F"
                        (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" (java-sget "P_FILL_ALPHA")
                          (dex-int-to-float 1)))
                      (dex-iput-object p "~VectorDrawable$VPath;" "fillType" "~Path$FillType;"
                        (if (dex-if-eq
                              (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" (java-sget "P_FILL_TYPE")
                                0) 1)
                          (dex-sget-object "~Path$FillType;" "EVEN_ODD" "~Path$FillType;")
                          (dex-sget-object "~Path$FillType;" "WINDING" "~Path$FillType;")))
                      (dex-invoke-virtual (dex-iget-object p "~VectorDrawable$VPath;" "path" "~Path;")
                        "~Path;" "setFillType" "(~Path$FillType;)V"
                        (dex-iget-object p "~VectorDrawable$VPath;" "fillType" "~Path$FillType;"))))))
              (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
            (when (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "name" "~String;"))
              (dex-invoke-virtual (java-field "targets") "~HashMap;" "put" "(~Object;~Object;)~Object;"
                (dex-iget-object p "~VectorDrawable$VPath;" "name" "~String;") p))
            (java-return p))))))
  (:method "color" "(~Resources;~Resources$Theme;~TypedArray;I)~Object;" (r theme a index) (:private :static)
    (let ((v (dex-invoke-virtual a "~TypedArray;" "peekValue" "(I)~TypedValue;" index)))
      (when (or
              (dex-if-eqz v)
              (dex-if-eq (dex-iget v "~TypedValue;" "type" "I") (dex-sget "~TypedValue;" "TYPE_NULL" "I")))
        (java-return 0))
      (when (and
              (dex-if-ge (dex-iget v "~TypedValue;" "type" "I")
                (dex-sget "~TypedValue;" "TYPE_FIRST_COLOR_INT" "I"))
              (dex-if-le (dex-iget v "~TypedValue;" "type" "I")
                (dex-sget "~TypedValue;" "TYPE_LAST_COLOR_INT" "I")))
        (java-return (dex-invoke-static "~ColorStateList;" "valueOf" "(I)~ColorStateList;"
                       (dex-iget v "~TypedValue;" "data" "I"))))
      (let ((id (dex-iget v "~TypedValue;" "resourceId" "I")))
        (when (and
                (and
                  (dex-if-nez id)
                  (dex-if-nez (dex-iget-object v "~TypedValue;" "string" "~CharSequence;")))
                (dex-if-nez (dex-invoke-virtual
                              (dex-invoke-interface
                                (dex-iget-object v "~TypedValue;" "string" "~CharSequence;") "~CharSequence;"
                                "toString" "()~String;") "~String;" "endsWith" "(~String;)Z"
                              (dex-const-string ".xml"))))
          (dex-try-with ((parser (dex-invoke-virtual r "~Resources;" "getXml" "(I)~XmlResourceParser;" id)))
            (let ((type 0))
              (java-loop ((and
                            (dex-if-ne
                              (setq type (dex-invoke-interface parser "~XmlResourceParser;" "next" "()I"))
                              (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                            (dex-if-ne type (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))))
              (when (and
                      (dex-if-eq type (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                      (dex-if-nez (dex-invoke-virtual
                                    (dex-invoke-interface parser "~XmlResourceParser;" "getName" "()~String;")
                                    "~String;" "equals" "(~Object;)Z" (dex-const-string "gradient"))))
                (java-return (java-static "gradient" r theme parser
                               (dex-invoke-static "~Xml;" "asAttributeSet" "(~XmlPullParser;)~AttributeSet;"
                                 parser)))))
            (:catch ("~XmlPullParserException;" "~IOException;" "~RuntimeException;") e)))
        (dex-try
          (java-return (dex-invoke-virtual a "~TypedArray;" "getColorStateList" "(I)~ColorStateList;" index))
          (:catch ("~RuntimeException;") e-2 (java-return 0))))))
  (:method "gradient" "(~Resources;~Resources$Theme;~XmlPullParser;~AttributeSet;)~Shader;"
      (r theme parser attrs) (:private :static)
    (let ((a (dex-invoke-static "~DrawableXml;" "obtain"
               "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;" r theme attrs
               (java-sget "GRADIENT_ATTRS"))))
      (let ((start 0))
        (let ((end 0))
          (let ((type 0))
            (let ((tile 0))
              (let ((center 0))
                (let ((x0 0))
                  (let ((y0 0))
                    (let ((x1 0))
                      (let ((y1 0))
                        (let ((cx 0))
                          (let ((cy 0))
                            (let ((radius 0))
                              (dex-try
                                (progn
                                  (setq start (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 0 0))
                                  (when (dex-if-nez (dex-invoke-virtual a "~TypedArray;" "hasValue" "(I)Z" 1))
                                    (setq center (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                                   (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 1 0))))
                                  (setq end (dex-invoke-virtual a "~TypedArray;" "getColor" "(II)I" 2 0))
                                  (setq type (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 3 0))
                                  (setq x0 (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 4
                                             (dex-int-to-float 0)))
                                  (setq y0 (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 5
                                             (dex-int-to-float 0)))
                                  (setq x1 (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 6
                                             (dex-int-to-float 0)))
                                  (setq y1 (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 7
                                             (dex-int-to-float 0)))
                                  (setq cx (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 8
                                             (dex-int-to-float 0)))
                                  (setq cy (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 9
                                             (dex-int-to-float 0)))
                                  (setq radius (dex-invoke-virtual a "~TypedArray;" "getFloat" "(IF)F" 10
                                                 (dex-int-to-float 0)))
                                  (setq tile (dex-invoke-virtual a "~TypedArray;" "getInt" "(II)I" 11 0)))
                                (:finally (dex-invoke-virtual a "~TypedArray;" "recycle" "()V")))
                              (let ((items (java-new "~ArrayList;" "()V")))
                                (let ((offsets (java-new "~ArrayList;" "()V")))
                                  (let ((depth (dex-invoke-interface parser "~XmlPullParser;" "getDepth" "()I")))
                                    (java-loop ((dex-if-nez (dex-invoke-static "~DrawableXml;" "child"
                                                              "(~XmlPullParser;I)Z" parser depth)))
                                      (when (dex-if-nez (dex-invoke-virtual
                                                          (dex-invoke-interface parser "~XmlPullParser;"
                                                            "getName" "()~String;") "~String;" "equals"
                                                          "(~Object;)Z" (dex-const-string "item")))
                                        (let ((i (dex-invoke-static "~DrawableXml;" "obtain"
                                                   "(~Resources;~Resources$Theme;~AttributeSet;[I)~TypedArray;"
                                                   r theme attrs (java-sget "GRADIENT_ITEM_ATTRS"))))
                                          (dex-try
                                            (progn
                                              (dex-invoke-virtual items "~ArrayList;" "add" "(~Object;)Z"
                                                (java-array "[I" (dex-invoke-virtual i "~TypedArray;"
                                                                   "getColor" "(II)I" 0 0)))
                                              (dex-invoke-virtual offsets "~ArrayList;" "add" "(~Object;)Z"
                                                (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                                                  (dex-invoke-virtual i "~TypedArray;" "getFloat" "(IF)F" 1
                                                    (dex-int-to-float 0)))))
                                            (:finally (dex-invoke-virtual i "~TypedArray;" "recycle" "()V")))))
                                      (dex-invoke-static "~DrawableXml;" "skip" "(~XmlPullParser;)V" parser))
                                    (let ((colors 0))
                                      (let ((positions 0))
                                        (if (not (dex-if-nez (dex-invoke-virtual items "~ArrayList;" "isEmpty"
                                                               "()Z")))
                                          (progn
                                            (setq colors (dex-new-array "[I" (dex-invoke-virtual items
                                                                               "~ArrayList;" "size" "()I")))
                                            (setq positions (dex-new-array "[F" (dex-invoke-virtual items
                                                                                  "~ArrayList;" "size" "()I")))
                                            (let* ((k 0))
                                              (java-loop ((dex-if-lt k (dex-array-length colors))
                                                          (setq k (dex-add-int k 1)))
                                                (let* ((%array-5 colors) (%index-6 k))
                                                  (dex-aput %array-5 %index-6
                                                    (dex-aget
                                                      (dex-check-cast "[I" (dex-invoke-virtual items
                                                                             "~ArrayList;" "get" "(I)~Object;"
                                                                             k)) 0)))
                                                (let* ((%array-7 positions) (%index-8 k))
                                                  (dex-aput %array-7 %index-8
                                                    (dex-invoke-virtual
                                                      (dex-check-cast "~Float;"
                                                        (dex-invoke-virtual offsets "~ArrayList;" "get"
                                                          "(I)~Object;" k)) "~Float;" "floatValue" "()F")))))
                                            (when (dex-if-eq (dex-array-length colors) 1)
                                              (setq colors (java-array "[I" (dex-aget colors 0)
                                                             (dex-aget colors 0))))
                                            (when (dex-if-ne (dex-array-length positions)
                                                    (dex-array-length colors))
                                              (setq positions 0)))
                                          (setq colors (if (dex-if-nez center)
                                                         (java-array "[I" start
                                                           (dex-invoke-virtual center "~Integer;" "intValue"
                                                             "()I") end)
                                                         (java-array "[I" start end))))
                                        (let ((mode (if (dex-if-eq tile 1)
                                                      (dex-sget-object "~Shader$TileMode;" "REPEAT"
                                                        "~Shader$TileMode;")
                                                      (if (dex-if-eq tile 2)
                                                        (dex-sget-object "~Shader$TileMode;" "MIRROR"
                                                          "~Shader$TileMode;")
                                                        (dex-sget-object "~Shader$TileMode;" "CLAMP"
                                                          "~Shader$TileMode;")))))
                                          (java-return (block switch-10
                                                         (let ((%switch-11 type))
                                                           (tagbody
                                                             (dex-sparse-switch %switch-11 ((1) case-12)
                                                               ((2) case-13) (:default case-14))
                                                             case-12
                                                             (return-from switch-10 (java-new
                                                                                      "~RadialGradient;"
                                                                                      "(FFF[I[F~Shader$TileMode;)V"
                                                                                      cx cy
                                                                                      (dex-invoke-static
                                                                                        "~Math;" "max" "(FF)F"
                                                                                        radius (dex-const-float
                                                                                                 #x3A83126F))
                                                                                      colors positions mode))
                                                             case-13
                                                             (return-from switch-10 (java-new
                                                                                      "~SweepGradient;"
                                                                                      "(FF[I[F)V" cx cy colors
                                                                                      positions))
                                                             case-14
                                                             (return-from switch-10 (java-new
                                                                                      "~LinearGradient;"
                                                                                      "(FFFF[I[F~Shader$TileMode;)V"
                                                                                      x0 y0 x1 y1 colors
                                                                                      positions mode))))))))))))))))))))))))))
  (:method "updateColors" "([I)Z" (state) (:private)
    (java-return (dex-invoke-static :self "updateColors" "(~VectorDrawable$Group;[I)Z" (java-field "root")
                   state)))
  (:method "updateColors" "(~VectorDrawable$Group;[I)Z" (g state) (:private :static)
    :form
    (let ((c 0) (p 0))
      (block method
        (let ((changed 0))
          (java-for-each (o "~ArrayList;"
                           (dex-iget-object g "~VectorDrawable$Group;" "children" "~ArrayList;")
                           :by dex-invoke-virtual)
            (if (java-instance c "~VectorDrawable$Group;" o)
              (setq changed (dex-or-int changed (dex-invoke-static :self "updateColors"
                                                  "(~VectorDrawable$Group;[I)Z" c state)))
              (when (java-instance p "~VectorDrawable$VPath;" o)
                (let ((fill (if (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "fillColors"
                                              "~ColorStateList;"))
                              (dex-invoke-virtual
                                (dex-iget-object p "~VectorDrawable$VPath;" "fillColors" "~ColorStateList;")
                                "~ColorStateList;" "getColorForState" "([II)I" state
                                (dex-invoke-virtual
                                  (dex-iget-object p "~VectorDrawable$VPath;" "fillColors" "~ColorStateList;")
                                  "~ColorStateList;" "getDefaultColor" "()I"))
                              0)))
                  (let ((stroke (if (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "strokeColors"
                                                  "~ColorStateList;"))
                                  (dex-invoke-virtual
                                    (dex-iget-object p "~VectorDrawable$VPath;" "strokeColors"
                                      "~ColorStateList;") "~ColorStateList;" "getColorForState" "([II)I" state
                                    (dex-invoke-virtual
                                      (dex-iget-object p "~VectorDrawable$VPath;" "strokeColors"
                                        "~ColorStateList;") "~ColorStateList;" "getDefaultColor" "()I"))
                                  0)))
                    (setq changed (dex-or-int changed (b2i (or
                                                             (dex-if-ne fill (dex-iget p
                                                                               "~VectorDrawable$VPath;"
                                                                               "fillColor" "I"))
                                                             (dex-if-ne stroke (dex-iget p
                                                                                 "~VectorDrawable$VPath;"
                                                                                 "strokeColor" "I"))))))
                    (dex-iput p "~VectorDrawable$VPath;" "fillColor" "I" fill)
                    (dex-iput p "~VectorDrawable$VPath;" "strokeColor" "I" stroke))))))
          (java-return changed)))))
  (:method "updateTint" "()Z" () (:private)
    (let ((old (java-field "tintFilter")))
      (java-set-field "tintFilter"
        (if (and (dex-if-nez (java-field "tint")) (dex-if-nez (java-field "tintMode")))
          (java-new "~PorterDuffColorFilter;" "(I~PorterDuff$Mode;)V"
            (dex-invoke-virtual (java-field "tint") "~ColorStateList;" "getColorForState" "([II)I"
              (dex-invoke-virtual this :self "getState" "()[I")
              (dex-invoke-virtual (java-field "tint") "~ColorStateList;" "getDefaultColor" "()I"))
            (java-field "tintMode"))
          0))
      (java-return (b2i (dex-if-ne old (java-field "tintFilter"))))))
  (:method "setTintList" "(~ColorStateList;)V" (tint) (:public)
    (java-set-field "tint" tint)
    (java-self "updateTint" this)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "setTintMode" "(~PorterDuff$Mode;)V" (tint-mode) (:public)
    (java-set-field "tintMode" tint-mode)
    (java-self "updateTint" this)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:method "isStateful" "()Z" () (:public)
    (java-return (b2i (or
                        (and
                          (dex-if-nez (java-field "tint"))
                          (dex-if-nez (dex-invoke-virtual (java-field "tint") "~ColorStateList;" "isStateful"
                                        "()Z")))
                        (dex-if-nez (java-static "stateful" (java-field "root")))))))
  (:method "stateful" "(~VectorDrawable$Group;)Z" (g) (:private :static)
    :form
    (let ((c 0) (p 0))
      (block method
        (java-for-each (o "~ArrayList;" (dex-iget-object g "~VectorDrawable$Group;" "children" "~ArrayList;")
                         :by dex-invoke-virtual)
          (when (and (java-instance c "~VectorDrawable$Group;" o) (dex-if-nez (java-static "stateful" c)))
            (java-return 1))
          (when (and
                  (java-instance p "~VectorDrawable$VPath;" o)
                  (or
                    (and
                      (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "fillColors" "~ColorStateList;"))
                      (dex-if-nez (dex-invoke-virtual
                                    (dex-iget-object p "~VectorDrawable$VPath;" "fillColors"
                                      "~ColorStateList;") "~ColorStateList;" "isStateful" "()Z")))
                    (and
                      (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "strokeColors"
                                    "~ColorStateList;"))
                      (dex-if-nez (dex-invoke-virtual
                                    (dex-iget-object p "~VectorDrawable$VPath;" "strokeColors"
                                      "~ColorStateList;") "~ColorStateList;" "isStateful" "()Z")))))
            (java-return 1)))
        (java-return 0))))
  (:method "onStateChange" "([I)Z" (state) (:protected)
    (let ((changed (dex-invoke-direct this :self "updateColors" "([I)Z" state)))
      (when (and
              (dex-if-nez (java-field "tint"))
              (dex-if-nez (dex-invoke-virtual (java-field "tint") "~ColorStateList;" "isStateful" "()Z")))
        (setq changed (dex-or-int changed (java-self "updateTint" this))))
      (java-return changed)))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (let ((b (dex-invoke-virtual this :self "getBounds" "()~Rect;")))
      (when (or
              (or
                (or
                  (dex-if-lez (dex-invoke-virtual b "~Rect;" "width" "()I"))
                  (dex-if-lez (dex-invoke-virtual b "~Rect;" "height" "()I")))
                (dex-if-lez (dex-cmpg-float (java-field "viewportWidth") (dex-int-to-float 0))))
              (dex-if-lez (dex-cmpg-float (java-field "viewportHeight") (dex-int-to-float 0))))
        (java-return))
      (let ((cf (if (dex-if-nez (java-field "filter")) (java-field "filter") (java-field "tintFilter"))))
        (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
          (dex-invoke-virtual canvas "~Canvas;" "clipRect" "(~Rect;)Z" b)
          (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
            (dex-int-to-float (dex-iget b "~Rect;" "left" "I"))
            (dex-int-to-float (dex-iget b "~Rect;" "top" "I")))
          (when (and
                  (dex-if-nez (java-field "autoMirrored"))
                  (dex-if-eq (dex-invoke-virtual this :self "getLayoutDirection" "()I") 1))
            (progn
              (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
                (dex-int-to-float (dex-invoke-virtual b "~Rect;" "width" "()I")) (dex-int-to-float 0))
              (dex-invoke-virtual canvas "~Canvas;" "scale" "(FF)V" (dex-int-to-float -1) (dex-int-to-float 1))))
          (dex-invoke-virtual canvas "~Canvas;" "scale" "(FF)V"
            (dex-div-float (dex-int-to-float (dex-invoke-virtual b "~Rect;" "width" "()I"))
              (java-field "viewportWidth"))
            (dex-div-float (dex-int-to-float (dex-invoke-virtual b "~Rect;" "height" "()I"))
              (java-field "viewportHeight")))
          (java-self "drawGroup" this canvas (java-field "root") cf
            (dex-mul-float (java-field "rootAlpha")
              (dex-div-float (dex-int-to-float (java-self "getAlpha" this)) (dex-const-float #x437F0000))))
          (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save)))))
  (:method "drawGroup" "(~Canvas;~VectorDrawable$Group;~ColorFilter;F)V" (canvas g cf alpha) (:private)
    :form
    (let ((c 0))
      (block method
        (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
          (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
            (dex-add-float (dex-iget g "~VectorDrawable$Group;" "translateX" "F")
              (dex-iget g "~VectorDrawable$Group;" "pivotX" "F"))
            (dex-add-float (dex-iget g "~VectorDrawable$Group;" "translateY" "F")
              (dex-iget g "~VectorDrawable$Group;" "pivotY" "F")))
          (dex-invoke-virtual canvas "~Canvas;" "rotate" "(F)V"
            (dex-iget g "~VectorDrawable$Group;" "rotation" "F"))
          (dex-invoke-virtual canvas "~Canvas;" "scale" "(FF)V"
            (dex-iget g "~VectorDrawable$Group;" "scaleX" "F")
            (dex-iget g "~VectorDrawable$Group;" "scaleY" "F"))
          (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V"
            (dex-neg-float (dex-iget g "~VectorDrawable$Group;" "pivotX" "F"))
            (dex-neg-float (dex-iget g "~VectorDrawable$Group;" "pivotY" "F")))
          (java-for-each (o "~ArrayList;"
                           (dex-iget-object g "~VectorDrawable$Group;" "children" "~ArrayList;")
                           :by dex-invoke-virtual)
            (when (java-instance c "~VectorDrawable$Group;" o)
              (progn (java-self "drawGroup" this canvas c cf alpha) (return-from continue)))
            (let ((p (dex-check-cast "~VectorDrawable$VPath;" o)))
              (when (dex-if-nez (dex-iget-boolean p "~VectorDrawable$VPath;" "clip" "Z"))
                (progn
                  (dex-invoke-virtual canvas "~Canvas;" "clipPath" "(~Path;)Z"
                    (dex-iget-object p "~VectorDrawable$VPath;" "path" "~Path;"))
                  (return-from continue)))
              (let ((path (dex-invoke-virtual p "~VectorDrawable$VPath;" "render" "()~Path;")))
                (when (or
                        (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "fillShader" "~Shader;"))
                        (dex-if-nez (dex-ushr-int (dex-iget p "~VectorDrawable$VPath;" "fillColor" "I") 24)))
                  (progn
                    (dex-invoke-virtual (java-field "fillPaint") "~Paint;" "setShader" "(~Shader;)~Shader;"
                      (dex-iget-object p "~VectorDrawable$VPath;" "fillShader" "~Shader;"))
                    (dex-invoke-virtual (java-field "fillPaint") "~Paint;" "setColor" "(I)V"
                      (if (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "fillShader" "~Shader;"))
                        -16777216
                        (dex-iget p "~VectorDrawable$VPath;" "fillColor" "I")))
                    (dex-invoke-virtual (java-field "fillPaint") "~Paint;" "setAlpha" "(I)V"
                      (dex-invoke-static "~Math;" "round" "(F)I"
                        (dex-mul-float
                          (dex-mul-float
                            (dex-int-to-float (dex-invoke-virtual (java-field "fillPaint") "~Paint;"
                                                "getAlpha" "()I"))
                            (dex-iget p "~VectorDrawable$VPath;" "fillAlpha" "F")) alpha)))
                    (dex-invoke-virtual (java-field "fillPaint") "~Paint;" "setColorFilter"
                      "(~ColorFilter;)~ColorFilter;" cf)
                    (dex-invoke-virtual path "~Path;" "setFillType" "(~Path$FillType;)V"
                      (dex-iget-object p "~VectorDrawable$VPath;" "fillType" "~Path$FillType;"))
                    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" path
                      (java-field "fillPaint"))))
                (when (and
                        (dex-if-gtz (dex-cmpl-float (dex-iget p "~VectorDrawable$VPath;" "strokeWidth" "F")
                                      (dex-int-to-float 0)))
                        (or
                          (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "strokeShader" "~Shader;"))
                          (dex-if-nez (dex-ushr-int (dex-iget p "~VectorDrawable$VPath;" "strokeColor" "I") 24))))
                  (progn
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setShader" "(~Shader;)~Shader;"
                      (dex-iget-object p "~VectorDrawable$VPath;" "strokeShader" "~Shader;"))
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setColor" "(I)V"
                      (if (dex-if-nez (dex-iget-object p "~VectorDrawable$VPath;" "strokeShader" "~Shader;"))
                        -16777216
                        (dex-iget p "~VectorDrawable$VPath;" "strokeColor" "I")))
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setAlpha" "(I)V"
                      (dex-invoke-static "~Math;" "round" "(F)I"
                        (dex-mul-float
                          (dex-mul-float
                            (dex-int-to-float (dex-invoke-virtual (java-field "strokePaint") "~Paint;"
                                                "getAlpha" "()I"))
                            (dex-iget p "~VectorDrawable$VPath;" "strokeAlpha" "F")) alpha)))
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setColorFilter"
                      "(~ColorFilter;)~ColorFilter;" cf)
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setStrokeWidth" "(F)V"
                      (dex-iget p "~VectorDrawable$VPath;" "strokeWidth" "F"))
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setStrokeCap" "(~Paint$Cap;)V"
                      (dex-iget-object p "~VectorDrawable$VPath;" "cap" "~Paint$Cap;"))
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setStrokeJoin" "(~Paint$Join;)V"
                      (dex-iget-object p "~VectorDrawable$VPath;" "join" "~Paint$Join;"))
                    (dex-invoke-virtual (java-field "strokePaint") "~Paint;" "setStrokeMiter" "(F)V"
                      (dex-iget p "~VectorDrawable$VPath;" "miter" "F"))
                    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" path
                      (java-field "strokePaint")))))))
          (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save)))))
  (:method "setAlpha" "(I)V" (alpha) (:public)
    (when (dex-if-ne (java-field "alpha") alpha)
      (progn (java-set-field "alpha" alpha) (dex-invoke-virtual this :self "invalidateSelf" "()V"))))
  (:get "getAlpha" "alpha")
  (:method "setColorFilter" "(~ColorFilter;)V" (color-filter) (:public)
    (java-set-field "filter" color-filter)
    (dex-invoke-virtual this :self "invalidateSelf" "()V"))
  (:get "getColorFilter" "filter")
  (:method "getOpacity" "()I" () (:public) (java-return (dex-sget "~PixelFormat;" "TRANSLUCENT" "I")))
  (:get "getIntrinsicWidth" "width")
  (:get "getIntrinsicHeight" "height")
  (:get "isAutoMirrored" "autoMirrored")
  (:method "setAutoMirrored" "(Z)V" (mirrored) (:public)
    (when (dex-if-ne (java-field "autoMirrored") mirrored)
      (progn (java-set-field "autoMirrored" mirrored) (dex-invoke-virtual this :self "invalidateSelf" "()V"))))
  (:method "mutate" "()~Drawable;" () (:public) (java-return this))
  (:method "parsePath" "(~String;~Path;)V" (d path) (:static)
    (let ((cur (dex-new-array "[F" 6)))
      (let ((prev 109))
        (let ((i 0))
          (let ((n (dex-invoke-virtual d "~String;" "length" "()I")))
            (let ((args (dex-new-array "[F" 16)))
              (java-loop ((dex-if-lt i n))
                (let ((c (dex-invoke-virtual d "~String;" "charAt" "(I)C" i)))
                  (when (or
                          (or
                            (not (dex-if-nez (dex-invoke-static "~Character;" "isLetter" "(C)Z" c)))
                            (dex-if-eq c 101))
                          (dex-if-eq c 69))
                    (progn (setq i (dex-add-int i 1)) (return-from continue)))
                  (let ((count 0))
                    (let ((j (dex-add-int i 1)))
                      (java-loop (t)
                        (java-loop ((and
                                      (dex-if-lt j n)
                                      (or
                                        (or
                                          (or
                                            (or
                                              (dex-if-eq (dex-invoke-virtual d "~String;" "charAt" "(I)C" j)
                                                32)
                                              (dex-if-eq (dex-invoke-virtual d "~String;" "charAt" "(I)C" j)
                                                44))
                                            (dex-if-eq (dex-invoke-virtual d "~String;" "charAt" "(I)C" j) 10))
                                          (dex-if-eq (dex-invoke-virtual d "~String;" "charAt" "(I)C" j) 9))
                                        (dex-if-eq (dex-invoke-virtual d "~String;" "charAt" "(I)C" j) 13))))
                          (setq j (dex-add-int j 1)))
                        (when (dex-if-ge j n) (return-from break))
                        (let ((s (dex-invoke-virtual d "~String;" "charAt" "(I)C" j)))
                          (when (not (or
                                       (or (or (dex-if-eq s 45) (dex-if-eq s 43)) (dex-if-eq s 46))
                                       (dex-if-nez (dex-invoke-static "~Character;" "isDigit" "(C)Z" s))))
                            (return-from break))
                          (let ((start j))
                            (let ((dot 0))
                              (let ((exp 0))
                                (when (or (dex-if-eq s 45) (dex-if-eq s 43)) (setq j (dex-add-int j 1)))
                                (java-loop ((dex-if-lt j n))
                                  (let ((t% (dex-invoke-virtual d "~String;" "charAt" "(I)C" j)))
                                    (when (dex-if-nez (dex-invoke-static "~Character;" "isDigit" "(C)Z" t%))
                                      (progn (setq j (dex-add-int j 1)) (return-from continue)))
                                    (when (and
                                            (and (dex-if-eq t% 46) (not (dex-if-nez dot)))
                                            (not (dex-if-nez exp)))
                                      (progn (setq dot 1) (setq j (dex-add-int j 1)) (return-from continue)))
                                    (when (and
                                            (or (dex-if-eq t% 101) (dex-if-eq t% 69))
                                            (not (dex-if-nez exp)))
                                      (progn
                                        (setq exp 1)
                                        (setq j (dex-add-int j 1))
                                        (when (and
                                                (dex-if-lt j n)
                                                (or
                                                  (dex-if-eq
                                                    (dex-invoke-virtual d "~String;" "charAt" "(I)C" j) 45)
                                                  (dex-if-eq
                                                    (dex-invoke-virtual d "~String;" "charAt" "(I)C" j) 43)))
                                          (setq j (dex-add-int j 1)))
                                        (return-from continue)))
                                    (return-from break)))
                                (when (dex-if-eq count (dex-array-length args))
                                  (setq args (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" args
                                               (dex-mul-int count 2))))
                                (dex-try
                                  (let* ((%array-16 args)
                                         (%index-17 (let* ((%old-18 count) (%new-19 (dex-add-int %old-18 1)))
                                                      (setq count %new-19)
                                                      %old-18)))
                                    (dex-aput %array-16 %index-17
                                      (dex-invoke-static "~Float;" "parseFloat" "(~String;)F"
                                        (dex-invoke-virtual d "~String;" "substring" "(II)~String;" start j))))
                                  (:catch ("Ljava/lang/NumberFormatException;") e
                                    (setq count (dex-sub-int count 1))
                                    (setq j (dex-add-int j 1))))
                                (when (and
                                        (and
                                          (or (dex-if-eq c 97) (dex-if-eq c 65))
                                          (or
                                            (dex-if-eq (dex-rem-int (dex-sub-int count 1) 7) 3)
                                            (dex-if-eq (dex-rem-int (dex-sub-int count 1) 7) 4)))
                                        (dex-if-gt (dex-sub-int j start) 1))
                                  (let ((num (dex-invoke-virtual d "~String;" "substring" "(II)~String;" start
                                               j)))
                                    (when (and
                                            (and
                                              (dex-if-gt (dex-invoke-virtual num "~String;" "length" "()I") 1)
                                              (or
                                                (dex-if-eq
                                                  (dex-invoke-virtual num "~String;" "charAt" "(I)C" 0) 48)
                                                (dex-if-eq
                                                  (dex-invoke-virtual num "~String;" "charAt" "(I)C" 0) 49)))
                                            (dex-if-nez (dex-invoke-static "~Character;" "isDigit" "(C)Z"
                                                          (dex-invoke-virtual num "~String;" "charAt" "(I)C" 1))))
                                      (progn
                                        (let* ((%array-22 args) (%index-23 (dex-sub-int count 1)))
                                          (dex-aput %array-22 %index-23
                                            (dex-int-to-float (dex-sub-int
                                                                (dex-invoke-virtual num "~String;" "charAt"
                                                                  "(I)C" 0) 48))))
                                        (setq j (dex-add-int start 1)))))))))))
                      (java-static "command" path cur prev c args count)
                      (setq prev c)
                      (setq i j)))))))))))
  (:method "command" "(~Path;[FCC[FI)V" (path cur prev cmd v count) (:private :static)
    (let ((x (dex-aget cur 0)))
      (let ((y (dex-aget cur 1)))
        (let ((cx (dex-aget cur 2)))
          (let ((cy (dex-aget cur 3)))
            (let ((sx (dex-aget cur 4)))
              (let ((sy (dex-aget cur 5)))
                (let ((step (block switch-1
                              (let ((%switch-2 cmd))
                                (tagbody
                                  (dex-sparse-switch %switch-2 ((122 90) case-3)
                                    ((109 77 108 76 116 84) case-4) ((104 72 118 86) case-5) ((99 67) case-6)
                                    ((115 83 113 81) case-7) ((97 65) case-8) (:default case-9))
                                  case-3
                                  (dex-invoke-virtual path "~Path;" "close" "()V")
                                  (setq x (setq cx sx))
                                  (setq y (setq cy sy))
                                  (dex-invoke-virtual path "~Path;" "moveTo" "(FF)V" x y)
                                  (return-from switch-1 -1)
                                  case-4
                                  (return-from switch-1 2)
                                  case-5
                                  (return-from switch-1 1)
                                  case-6
                                  (return-from switch-1 6)
                                  case-7
                                  (return-from switch-1 4)
                                  case-8
                                  (return-from switch-1 7)
                                  case-9
                                  (return-from switch-1 -1))))))
                  (when (dex-if-ltz step)
                    (progn
                      (let* ((%array-10 cur) (%index-11 0)) (dex-aput %array-10 %index-11 x))
                      (let* ((%array-12 cur) (%index-13 1)) (dex-aput %array-12 %index-13 y))
                      (let* ((%array-14 cur) (%index-15 2)) (dex-aput %array-14 %index-15 cx))
                      (let* ((%array-16 cur) (%index-17 3)) (dex-aput %array-16 %index-17 cy))
                      (let* ((%array-18 cur) (%index-19 4)) (dex-aput %array-18 %index-19 sx))
                      (let* ((%array-20 cur) (%index-21 5)) (dex-aput %array-20 %index-21 sy))
                      (java-return)))
                  (when (and (dex-if-eqz count) (dex-if-gtz step)) (java-return))
                  (let* ((k 0))
                    (java-loop ((dex-if-le (dex-add-int k step) count) (setq k (dex-add-int k step)))
                      (block break-24
                        (let ((%switch-25 cmd))
                          (tagbody
                            (dex-sparse-switch %switch-25 ((109) case-26) ((77) case-27) ((108) case-28)
                              ((76) case-29) ((104) case-30) ((72) case-31) ((118) case-32) ((86) case-33)
                              ((99) case-34) ((67) case-35) ((115 83) case-36) ((113 81) case-37)
                              ((116 84) case-38) ((97 65) case-39) (:default case-40))
                            case-26
                            (setq x (dex-add-float x (dex-aget v k)))
                            (setq y (dex-add-float y (dex-aget v (dex-add-int k 1))))
                            (if (dex-if-gtz k)
                              (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                              (progn
                                (dex-invoke-virtual path "~Path;" "moveTo" "(FF)V" x y)
                                (setq sx x)
                                (setq sy y)))
                            (return-from break-24)
                            case-27
                            (setq x (dex-aget v k))
                            (setq y (dex-aget v (dex-add-int k 1)))
                            (if (dex-if-gtz k)
                              (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                              (progn
                                (dex-invoke-virtual path "~Path;" "moveTo" "(FF)V" x y)
                                (setq sx x)
                                (setq sy y)))
                            (return-from break-24)
                            case-28
                            (setq x (dex-add-float x (dex-aget v k)))
                            (setq y (dex-add-float y (dex-aget v (dex-add-int k 1))))
                            (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                            (return-from break-24)
                            case-29
                            (setq x (dex-aget v k))
                            (setq y (dex-aget v (dex-add-int k 1)))
                            (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                            (return-from break-24)
                            case-30
                            (setq x (dex-add-float x (dex-aget v k)))
                            (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                            (return-from break-24)
                            case-31
                            (setq x (dex-aget v k))
                            (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                            (return-from break-24)
                            case-32
                            (setq y (dex-add-float y (dex-aget v k)))
                            (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                            (return-from break-24)
                            case-33
                            (setq y (dex-aget v k))
                            (dex-invoke-virtual path "~Path;" "lineTo" "(FF)V" x y)
                            (return-from break-24)
                            case-34
                            (dex-invoke-virtual path "~Path;" "cubicTo" "(FFFFFF)V"
                              (dex-add-float x (dex-aget v k))
                              (dex-add-float y (dex-aget v (dex-add-int k 1)))
                              (dex-add-float x (dex-aget v (dex-add-int k 2)))
                              (dex-add-float y (dex-aget v (dex-add-int k 3)))
                              (dex-add-float x (dex-aget v (dex-add-int k 4)))
                              (dex-add-float y (dex-aget v (dex-add-int k 5))))
                            (setq cx (dex-add-float x (dex-aget v (dex-add-int k 2))))
                            (setq cy (dex-add-float y (dex-aget v (dex-add-int k 3))))
                            (setq x (dex-add-float x (dex-aget v (dex-add-int k 4))))
                            (setq y (dex-add-float y (dex-aget v (dex-add-int k 5))))
                            (return-from break-24)
                            case-35
                            (dex-invoke-virtual path "~Path;" "cubicTo" "(FFFFFF)V" (dex-aget v k)
                              (dex-aget v (dex-add-int k 1)) (dex-aget v (dex-add-int k 2))
                              (dex-aget v (dex-add-int k 3)) (dex-aget v (dex-add-int k 4))
                              (dex-aget v (dex-add-int k 5)))
                            (setq cx (dex-aget v (dex-add-int k 2)))
                            (setq cy (dex-aget v (dex-add-int k 3)))
                            (setq x (dex-aget v (dex-add-int k 4)))
                            (setq y (dex-aget v (dex-add-int k 5)))
                            (return-from break-24)
                            case-36
                            (let ((rx x))
                              (let ((ry y))
                                (when (dex-if-gez (dex-invoke-virtual (dex-const-string "cCsS") "~String;"
                                                    "indexOf" "(I)I" prev))
                                  (progn
                                    (setq rx (dex-sub-float (dex-mul-float (dex-int-to-float 2) x) cx))
                                    (setq ry (dex-sub-float (dex-mul-float (dex-int-to-float 2) y) cy))))
                                (let ((x2 (if (dex-if-eq cmd 115)
                                            (dex-add-float x (dex-aget v k))
                                            (dex-aget v k))))
                                  (let ((y2 (if (dex-if-eq cmd 115)
                                              (dex-add-float y (dex-aget v (dex-add-int k 1)))
                                              (dex-aget v (dex-add-int k 1)))))
                                    (let ((x3 (if (dex-if-eq cmd 115)
                                                (dex-add-float x (dex-aget v (dex-add-int k 2)))
                                                (dex-aget v (dex-add-int k 2)))))
                                      (let ((y3 (if (dex-if-eq cmd 115)
                                                  (dex-add-float y (dex-aget v (dex-add-int k 3)))
                                                  (dex-aget v (dex-add-int k 3)))))
                                        (dex-invoke-virtual path "~Path;" "cubicTo" "(FFFFFF)V" rx ry x2 y2 x3
                                          y3)
                                        (setq cx x2)
                                        (setq cy y2)
                                        (setq x x3)
                                        (setq y y3)))))))
                            (return-from break-24)
                            case-37
                            (let ((x1 (if (dex-if-eq cmd 113) (dex-add-float x (dex-aget v k)) (dex-aget v k))))
                              (let ((y1 (if (dex-if-eq cmd 113)
                                          (dex-add-float y (dex-aget v (dex-add-int k 1)))
                                          (dex-aget v (dex-add-int k 1)))))
                                (let ((x2-2 (if (dex-if-eq cmd 113)
                                              (dex-add-float x (dex-aget v (dex-add-int k 2)))
                                              (dex-aget v (dex-add-int k 2)))))
                                  (let ((y2-2 (if (dex-if-eq cmd 113)
                                                (dex-add-float y (dex-aget v (dex-add-int k 3)))
                                                (dex-aget v (dex-add-int k 3)))))
                                    (dex-invoke-virtual path "~Path;" "quadTo" "(FFFF)V" x1 y1 x2-2 y2-2)
                                    (setq cx x1)
                                    (setq cy y1)
                                    (setq x x2-2)
                                    (setq y y2-2)))))
                            (return-from break-24)
                            case-38
                            (let ((rx-2 x))
                              (let ((ry-2 y))
                                (when (dex-if-gez (dex-invoke-virtual (dex-const-string "qQtT") "~String;"
                                                    "indexOf" "(I)I" prev))
                                  (progn
                                    (setq rx-2 (dex-sub-float (dex-mul-float (dex-int-to-float 2) x) cx))
                                    (setq ry-2 (dex-sub-float (dex-mul-float (dex-int-to-float 2) y) cy))))
                                (let ((x2-3 (if (dex-if-eq cmd 116)
                                              (dex-add-float x (dex-aget v k))
                                              (dex-aget v k))))
                                  (let ((y2-3 (if (dex-if-eq cmd 116)
                                                (dex-add-float y (dex-aget v (dex-add-int k 1)))
                                                (dex-aget v (dex-add-int k 1)))))
                                    (dex-invoke-virtual path "~Path;" "quadTo" "(FFFF)V" rx-2 ry-2 x2-3 y2-3)
                                    (setq cx rx-2)
                                    (setq cy ry-2)
                                    (setq x x2-3)
                                    (setq y y2-3)))))
                            (return-from break-24)
                            case-39
                            (let ((ex (if (dex-if-eq cmd 97)
                                        (dex-add-float x (dex-aget v (dex-add-int k 5)))
                                        (dex-aget v (dex-add-int k 5)))))
                              (let ((ey (if (dex-if-eq cmd 97)
                                          (dex-add-float y (dex-aget v (dex-add-int k 6)))
                                          (dex-aget v (dex-add-int k 6)))))
                                (java-static "arc" path x y ex ey (dex-aget v k)
                                  (dex-aget v (dex-add-int k 1)) (dex-aget v (dex-add-int k 2))
                                  (b2i (dex-if-nez (dex-cmpl-float (dex-aget v (dex-add-int k 3))
                                                     (dex-int-to-float 0))))
                                  (b2i (dex-if-nez (dex-cmpl-float (dex-aget v (dex-add-int k 4))
                                                     (dex-int-to-float 0)))))
                                (setq x (setq cx ex))
                                (setq y (setq cy ey))))
                            (return-from break-24)
                            case-40
                            (return-from break-24))))
                      (setq prev cmd)))
                  (when (dex-if-ltz (dex-invoke-virtual (dex-const-string "cCsSqQtT") "~String;" "indexOf"
                                      "(I)I" cmd))
                    (progn (setq cx x) (setq cy y)))
                  (let* ((%array-41 cur) (%index-42 0)) (dex-aput %array-41 %index-42 x))
                  (let* ((%array-43 cur) (%index-44 1)) (dex-aput %array-43 %index-44 y))
                  (let* ((%array-45 cur) (%index-46 2)) (dex-aput %array-45 %index-46 cx))
                  (let* ((%array-47 cur) (%index-48 3)) (dex-aput %array-47 %index-48 cy))
                  (let* ((%array-49 cur) (%index-50 4)) (dex-aput %array-49 %index-50 sx))
                  (let* ((%array-51 cur) (%index-52 5)) (dex-aput %array-51 %index-52 sy))))))))))
  (:method "arc" "(~Path;FFFFFFFZZ)V" (p x0 y0 x1 y1 a b theta large sweep) (:private :static)
    (let ((theta-d (dex-invoke-static "~Math;" "toRadians" "(D)D" (dex-float-to-double theta))))
      (let ((cos-theta (dex-invoke-static "~Math;" "cos" "(D)D" theta-d)))
        (let ((sin-theta (dex-invoke-static "~Math;" "sin" "(D)D" theta-d)))
          (let ((x0p (dex-div-double
                       (dex-add-double (dex-mul-double (dex-float-to-double x0) cos-theta)
                         (dex-mul-double (dex-float-to-double y0) sin-theta)) (dex-float-to-double a))))
            (let ((y0p (dex-div-double
                         (dex-add-double (dex-mul-double (dex-float-to-double (dex-neg-float x0)) sin-theta)
                           (dex-mul-double (dex-float-to-double y0) cos-theta)) (dex-float-to-double b))))
              (let ((x1p (dex-div-double
                           (dex-add-double (dex-mul-double (dex-float-to-double x1) cos-theta)
                             (dex-mul-double (dex-float-to-double y1) sin-theta)) (dex-float-to-double a))))
                (let ((y1p (dex-div-double
                             (dex-add-double
                               (dex-mul-double (dex-float-to-double (dex-neg-float x1)) sin-theta)
                               (dex-mul-double (dex-float-to-double y1) cos-theta)) (dex-float-to-double b))))
                  (let ((dx (dex-sub-double x0p x1p)))
                    (let ((dy (dex-sub-double y0p y1p)))
                      (let ((xm (dex-div-double (dex-add-double x0p x1p) (dex-int-to-double 2))))
                        (let ((ym (dex-div-double (dex-add-double y0p y1p) (dex-int-to-double 2))))
                          (let ((dsq (dex-add-double (dex-mul-double dx dx) (dex-mul-double dy dy))))
                            (when (dex-if-eqz (dex-cmpl-double dsq (dex-const-double #x0))) (java-return))
                            (let ((disc (dex-sub-double
                                          (dex-div-double (dex-const-double #x3FF0000000000000) dsq)
                                          (dex-div-double (dex-const-double #x3FF0000000000000)
                                            (dex-const-double #x4010000000000000)))))
                              (when (dex-if-ltz (dex-cmpg-double disc (dex-const-double #x0)))
                                (let ((adjust (dex-double-to-float (dex-div-double
                                                                     (dex-invoke-static "~Math;" "sqrt" "(D)D"
                                                                       dsq) (dex-const-double
                                                                              #x3FFFFFF583A53B8E)))))
                                  (java-static "arc" p x0 y0 x1 y1 (dex-mul-float a adjust)
                                    (dex-mul-float b adjust) theta large sweep)
                                  (java-return)))
                              (let ((s (dex-invoke-static "~Math;" "sqrt" "(D)D" disc)))
                                (let ((sdx (dex-mul-double s dx)))
                                  (let ((sdy (dex-mul-double s dy)))
                                    (let ((cx 0))
                                      (let ((cy 0))
                                        (if (dex-if-eq large sweep)
                                          (progn
                                            (setq cx (dex-sub-double xm sdy))
                                            (setq cy (dex-add-double ym sdx)))
                                          (progn
                                            (setq cx (dex-add-double xm sdy))
                                            (setq cy (dex-sub-double ym sdx))))
                                        (let ((eta0 (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                                      (dex-sub-double y0p cy) (dex-sub-double x0p cx))))
                                          (let ((eta1 (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                                        (dex-sub-double y1p cy) (dex-sub-double x1p cx))))
                                            (let ((sweep-angle (dex-sub-double eta1 eta0)))
                                              (when (dex-if-ne sweep (b2i (dex-if-gez (dex-cmpl-double
                                                                                        sweep-angle (dex-int-to-double
                                                                                                      0)))))
                                                (setq sweep-angle (dex-add-double sweep-angle
                                                                    (if (dex-if-gtz (dex-cmpl-double
                                                                                      sweep-angle (dex-int-to-double
                                                                                                    0)))
                                                                      (dex-mul-double (dex-int-to-double -2)
                                                                        (dex-sget-wide "~Math;" "PI" "D"))
                                                                      (dex-mul-double (dex-int-to-double 2)
                                                                        (dex-sget-wide "~Math;" "PI" "D"))))))
                                              (setq cx (dex-mul-double cx (dex-float-to-double a)))
                                              (setq cy (dex-mul-double cy (dex-float-to-double b)))
                                              (let ((tcx cx))
                                                (setq cx (dex-sub-double (dex-mul-double cx cos-theta)
                                                           (dex-mul-double cy sin-theta)))
                                                (setq cy (dex-add-double (dex-mul-double tcx sin-theta)
                                                           (dex-mul-double cy cos-theta)))
                                                (java-static "arcToBezier" p cx cy (dex-float-to-double a)
                                                  (dex-float-to-double b) (dex-float-to-double x0)
                                                  (dex-float-to-double y0) theta-d eta0 sweep-angle))))))))))))))))))))))))
  (:method "arcToBezier" "(~Path;DDDDDDDDD)V" (p cx cy a b e1x e1y theta start sweep) (:private :static)
    (let ((segments (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                         (dex-invoke-static "~Math;" "abs" "(D)D"
                                           (dex-div-double (dex-mul-double sweep (dex-int-to-double 4))
                                             (dex-sget-wide "~Math;" "PI" "D")))))))
      (let ((eta1 start))
        (let ((cos-theta (dex-invoke-static "~Math;" "cos" "(D)D" theta)))
          (let ((sin-theta (dex-invoke-static "~Math;" "sin" "(D)D" theta)))
            (let ((cos-eta1 (dex-invoke-static "~Math;" "cos" "(D)D" eta1)))
              (let ((sin-eta1 (dex-invoke-static "~Math;" "sin" "(D)D" eta1)))
                (let ((ep1x (dex-sub-double
                              (dex-mul-double (dex-mul-double (dex-neg-double a) cos-theta) sin-eta1)
                              (dex-mul-double (dex-mul-double b sin-theta) cos-eta1))))
                  (let ((ep1y (dex-add-double
                                (dex-mul-double (dex-mul-double (dex-neg-double a) sin-theta) sin-eta1)
                                (dex-mul-double (dex-mul-double b cos-theta) cos-eta1))))
                    (let ((angle-per-segment (dex-div-double sweep (dex-int-to-double segments))))
                      (let* ((i 0))
                        (java-loop ((dex-if-lt i segments)
                                    (let* ((%old-3 i) (%new-4 (dex-add-int %old-3 1))) (setq i %new-4) %old-3))
                          (let ((eta2 (dex-add-double eta1 angle-per-segment)))
                            (let ((sin-eta2 (dex-invoke-static "~Math;" "sin" "(D)D" eta2)))
                              (let ((cos-eta2 (dex-invoke-static "~Math;" "cos" "(D)D" eta2)))
                                (let ((e2x (dex-sub-double
                                             (dex-add-double cx (dex-mul-double (dex-mul-double a cos-theta)
                                                                  cos-eta2))
                                             (dex-mul-double (dex-mul-double b sin-theta) sin-eta2))))
                                  (let ((e2y (dex-add-double
                                               (dex-add-double cy (dex-mul-double (dex-mul-double a sin-theta)
                                                                    cos-eta2))
                                               (dex-mul-double (dex-mul-double b cos-theta) sin-eta2))))
                                    (let ((ep2x (dex-sub-double
                                                  (dex-mul-double
                                                    (dex-mul-double (dex-neg-double a) cos-theta) sin-eta2)
                                                  (dex-mul-double (dex-mul-double b sin-theta) cos-eta2))))
                                      (let ((ep2y (dex-add-double
                                                    (dex-mul-double
                                                      (dex-mul-double (dex-neg-double a) sin-theta) sin-eta2)
                                                    (dex-mul-double (dex-mul-double b cos-theta) cos-eta2))))
                                        (let ((tan-diff2 (dex-invoke-static "~Math;" "tan" "(D)D"
                                                           (dex-div-double (dex-sub-double eta2 eta1)
                                                             (dex-int-to-double 2)))))
                                          (let ((alpha (dex-div-double
                                                         (dex-mul-double
                                                           (dex-invoke-static "~Math;" "sin" "(D)D"
                                                             (dex-sub-double eta2 eta1))
                                                           (dex-sub-double
                                                             (dex-invoke-static "~Math;" "sqrt" "(D)D"
                                                               (dex-add-double (dex-int-to-double 4)
                                                                 (dex-mul-double
                                                                   (dex-mul-double (dex-int-to-double 3)
                                                                     tan-diff2) tan-diff2)))
                                                             (dex-int-to-double 1))) (dex-int-to-double 3))))
                                            (let ((q1x (dex-add-double e1x (dex-mul-double alpha ep1x))))
                                              (let ((q1y (dex-add-double e1y (dex-mul-double alpha ep1y))))
                                                (let ((q2x (dex-sub-double e2x (dex-mul-double alpha ep2x))))
                                                  (let ((q2y (dex-sub-double e2y (dex-mul-double alpha ep2y))))
                                                    (dex-invoke-virtual p "~Path;" "rLineTo" "(FF)V"
                                                      (dex-int-to-float 0) (dex-int-to-float 0))
                                                    (dex-invoke-virtual p "~Path;" "cubicTo" "(FFFFFF)V"
                                                      (dex-double-to-float q1x) (dex-double-to-float q1y)
                                                      (dex-double-to-float q2x) (dex-double-to-float q2y)
                                                      (dex-double-to-float e2x) (dex-double-to-float e2y))
                                                    (setq eta1 eta2)
                                                    (setq e1x e2x)
                                                    (setq e1y e2y)
                                                    (setq ep1x ep2x)
                                                    (setq ep1y ep2y))))))))))))))))))))))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "VECTOR_ATTRS" (java-array "[I" 16843097 16843093 16843778 16843779 16843041 16843551 16843754))
    (java-sput "GROUP_ATTRS" (java-array "[I" 16842755 16843558 16843189 16843190 16843556 16843557 16843866
                               16843867))
    (java-sput "PATH_ATTRS" (java-array "[I" 16842755 16843781 16843780 16843782 16843783 16843784 16843785
                              16843786 16843787 16843788 16843789 16843979 16843980 16844062))
    (java-sput "CLIP_ATTRS" (java-array "[I" 16842755 16843781))
    (java-sput "GRADIENT_ATTRS"
      (java-array "[I" 16843165 16843275 16843166 16843169 16844048 16844049 16844050 16844051 16843170
        16843171 16843172 16843265))
    (java-sput "GRADIENT_ITEM_ATTRS" (java-array "[I" 16843173 16844052))))
(java-class "~VectorDrawable$Group;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~VectorDrawable;")
  (:field "name" "~String;")
  (:field "rotation" "F")
  (:field "pivotX" "F")
  (:field "pivotY" "F")
  (:field "scaleX" "F")
  (:field "scaleY" "F")
  (:field "translateX" "F")
  (:field "translateY" "F")
  (:field "children" "~ArrayList;" (:final))
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "scaleX" (dex-int-to-float 1))
    (java-set-field "scaleY" (dex-int-to-float 1))
    (java-set-field "children" (java-new "~ArrayList;" "()V"))))
(java-class "~VectorDrawable$VPath;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~VectorDrawable;")
  (:field "name" "~String;")
  (:field "path" "~Path;" (:final))
  (:field "clip" "Z")
  (:field "fillColors" "~ColorStateList;")
  (:field "strokeColors" "~ColorStateList;")
  (:field "fillShader" "~Shader;")
  (:field "strokeShader" "~Shader;")
  (:field "fillColor" "I")
  (:field "strokeColor" "I")
  (:field "strokeWidth" "F")
  (:field "fillAlpha" "F")
  (:field "strokeAlpha" "F")
  (:field "trimStart" "F")
  (:field "trimEnd" "F")
  (:field "trimOffset" "F")
  (:field "miter" "F")
  (:field "cap" "~Paint$Cap;")
  (:field "join" "~Paint$Join;")
  (:field "fillType" "~Path$FillType;")
  (:field "trimmed" "~Path;")
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "path" (java-new "~Path;" "()V"))
    (java-set-field "fillAlpha" (dex-int-to-float 1))
    (java-set-field "strokeAlpha" (dex-int-to-float 1))
    (java-set-field "trimEnd" (dex-int-to-float 1))
    (java-set-field "miter" (dex-int-to-float 4))
    (java-set-field "cap" (dex-sget-object "~Paint$Cap;" "BUTT" "~Paint$Cap;"))
    (java-set-field "join" (dex-sget-object "~Paint$Join;" "MITER" "~Paint$Join;"))
    (java-set-field "fillType" (dex-sget-object "~Path$FillType;" "WINDING" "~Path$FillType;")))
  (:method "render" "()~Path;" () ()
    (when (and
            (dex-if-eqz (dex-cmpl-float (java-field "trimStart") (dex-int-to-float 0)))
            (dex-if-eqz (dex-cmpl-float (java-field "trimEnd") (dex-int-to-float 1))))
      (java-return (java-field "path")))
    (when (dex-if-eqz (java-field "trimmed")) (java-set-field "trimmed" (java-new "~Path;" "()V")))
    (dex-invoke-virtual (java-field "trimmed") "~Path;" "reset" "()V")
    (let ((start (dex-rem-float (dex-add-float (java-field "trimStart") (java-field "trimOffset"))
                   (dex-int-to-float 1))))
      (let ((end (dex-rem-float (dex-add-float (java-field "trimEnd") (java-field "trimOffset"))
                   (dex-int-to-float 1))))
        (when (dex-if-lez (dex-cmpg-float (dex-sub-float (java-field "trimEnd") (java-field "trimStart"))
                            (dex-int-to-float 0)))
          (java-return (java-field "trimmed")))
        (let ((m (java-new "~PathMeasure;" "(~Path;Z)V" (java-field "path") 0)))
          (let ((len (dex-invoke-virtual m "~PathMeasure;" "getLength" "()F")))
            (setq start (dex-mul-float start len))
            (setq end (dex-mul-float end len))
            (if (dex-if-gtz (dex-cmpl-float start end))
              (progn
                (dex-invoke-virtual m "~PathMeasure;" "getSegment" "(FF~Path;Z)Z" start len
                  (java-field "trimmed") 1)
                (dex-invoke-virtual m "~PathMeasure;" "getSegment" "(FF~Path;Z)Z" (dex-int-to-float 0) end
                  (java-field "trimmed") 1))
              (dex-invoke-virtual m "~PathMeasure;" "getSegment" "(FF~Path;Z)Z" start end
                (java-field "trimmed") 1))
            (dex-invoke-virtual (java-field "trimmed") "~Path;" "rLineTo" "(FF)V" (dex-int-to-float 0)
              (dex-int-to-float 0))
            (dex-invoke-virtual (java-field "trimmed") "~Path;" "setFillType" "(~Path$FillType;)V"
              (java-field "fillType"))
            (java-return (java-field "trimmed"))))))))
(java-class "~OvalShape;"
  (:super "~RectShape;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "draw" "(~Canvas;~Paint;)V" (canvas paint) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawOval" "(~RectF;~Paint;)V"
      (dex-invoke-virtual this :self "rect" "()~RectF;") paint))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (let ((r (dex-invoke-virtual this :self "rect" "()~RectF;")))
      (dex-invoke-virtual outline "~Outline;" "setOval" "(IIII)V"
        (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                             (dex-float-to-double (dex-iget r "~RectF;" "left" "F"))))
        (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                             (dex-float-to-double (dex-iget r "~RectF;" "top" "F"))))
        (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                             (dex-float-to-double (dex-iget r "~RectF;" "right" "F"))))
        (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                             (dex-float-to-double (dex-iget r "~RectF;" "bottom" "F")))))))
  (:method "onResize" "(FF)V" (width height) (:protected)
    (dex-invoke-super this "~RectShape;" "onResize" "(FF)V" width height))
  (:method "clone" "()~OvalShape;" () (:public)
    (java-return (dex-check-cast :self (dex-invoke-super this "~RectShape;" "clone" "()~RectShape;"))))
  (:bridge "clone" "()~RectShape;" "()~OvalShape;")
  (:bridge "clone" "()~Shape;" "()~OvalShape;")
  (:bridge "clone" "()~Object;" "()~OvalShape;"))
(java-class "~RectShape;"
  (:super "~Shape;" :access (:public) :source t)
  (:field "rect" "~RectF;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Shape;" "<init>" "()V")
    (java-set-field "rect" (java-new "~RectF;" "()V")))
  (:method "draw" "(~Canvas;~Paint;)V" (canvas paint) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawRect" "(~RectF;~Paint;)V" (java-field "rect") paint))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (dex-invoke-virtual outline "~Outline;" "setRect" "(IIII)V"
      (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                           (dex-float-to-double (dex-iget (java-field "rect") "~RectF;" "left" "F"))))
      (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                           (dex-float-to-double (dex-iget (java-field "rect") "~RectF;" "top" "F"))))
      (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                           (dex-float-to-double (dex-iget (java-field "rect") "~RectF;" "right" "F"))))
      (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                           (dex-float-to-double (dex-iget (java-field "rect") "~RectF;" "bottom" "F"))))))
  (:method "onResize" "(FF)V" (width height) (:protected)
    (dex-invoke-virtual (java-field "rect") "~RectF;" "set" "(FFFF)V" (dex-int-to-float 0)
      (dex-int-to-float 0) width height))
  (:get "rect" "rect" (:protected :final))
  (:method "clone" "()~RectShape;" () (:public)
    (let ((s (dex-check-cast :self (dex-invoke-super this "~Shape;" "clone" "()~Shape;"))))
      (dex-iput-object s :self "rect" "~RectF;" (java-new "~RectF;" "(~RectF;)V" (java-field "rect")))
      (java-return s)))
  (:bridge "clone" "()~Shape;" "()~RectShape;")
  (:bridge "clone" "()~Object;" "()~RectShape;"))
(java-class "~RoundRectShape;"
  (:super "~RectShape;" :access (:public) :source t)
  (:fields "[F" (:private :final) "outerRadii" "innerRadii")
  (:fields "~RectF;" (:private :final) "inset" "innerRect")
  (:field "path" "~Path;" (:private))
  (:method "<init>" "([F~RectF;[F)V" (outer-radii inset inner-radii) (:public :constructor)
    (dex-invoke-direct this "~RectShape;" "<init>" "()V")
    (java-set-field "path" (java-new "~Path;" "()V"))
    (when (and (dex-if-nez outer-radii) (dex-if-lt (dex-array-length outer-radii) 8))
      (dex-throw (java-new "~ArrayIndexOutOfBoundsException;" "(~String;)V"
                   (dex-const-string "outer radii must have >= 8 values"))))
    (when (and (dex-if-nez inner-radii) (dex-if-lt (dex-array-length inner-radii) 8))
      (dex-throw (java-new "~ArrayIndexOutOfBoundsException;" "(~String;)V"
                   (dex-const-string "inner radii must have >= 8 values"))))
    (java-set-field "outerRadii" outer-radii)
    (java-set-field "inset" inset)
    (java-set-field "innerRadii" inner-radii)
    (java-set-field "innerRect" (if (dex-if-nez inset) (java-new "~RectF;" "()V") 0)))
  (:method "draw" "(~Canvas;~Paint;)V" (canvas paint) (:public)
    (dex-invoke-virtual canvas "~Canvas;" "drawPath" "(~Path;~Paint;)V" (java-field "path") paint))
  (:method "getOutline" "(~Outline;)V" (outline) (:public)
    (when (dex-if-nez (java-field "innerRect")) (java-return))
    (let ((r (dex-invoke-virtual this :self "rect" "()~RectF;")))
      (let ((radius (if (dex-if-nez (java-field "outerRadii"))
                      (dex-aget (java-field "outerRadii") 0)
                      (dex-int-to-float 0))))
        (let* ((i 1))
          (java-loop ((and (dex-if-nez (java-field "outerRadii")) (dex-if-lt i 8)) (setq i (dex-add-int i 1)))
            (when (dex-if-nez (dex-cmpl-float (dex-aget (java-field "outerRadii") i) radius))
              (progn
                (dex-invoke-virtual outline "~Outline;" "setConvexPath" "(~Path;)V" (java-field "path"))
                (java-return)))))
        (dex-invoke-virtual outline "~Outline;" "setRoundRect" "(IIIIF)V"
          (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                               (dex-float-to-double (dex-iget r "~RectF;" "left" "F"))))
          (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                               (dex-float-to-double (dex-iget r "~RectF;" "top" "F"))))
          (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                               (dex-float-to-double (dex-iget r "~RectF;" "right" "F"))))
          (dex-double-to-int (dex-invoke-static "~Math;" "floor" "(D)D"
                               (dex-float-to-double (dex-iget r "~RectF;" "bottom" "F")))) radius))))
  (:method "onResize" "(FF)V" (w h) (:protected)
    (dex-invoke-super this "~RectShape;" "onResize" "(FF)V" w h)
    (let ((r (dex-invoke-virtual this :self "rect" "()~RectF;")))
      (dex-invoke-virtual (java-field "path") "~Path;" "reset" "()V")
      (if (dex-if-nez (java-field "outerRadii"))
        (dex-invoke-virtual (java-field "path") "~Path;" "addRoundRect" "(~RectF;[F~Path$Direction;)V" r
          (java-field "outerRadii") (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;"))
        (dex-invoke-virtual (java-field "path") "~Path;" "addRect" "(~RectF;~Path$Direction;)V" r
          (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;")))
      (when (dex-if-nez (java-field "innerRect"))
        (progn
          (dex-invoke-virtual (java-field "innerRect") "~RectF;" "set" "(FFFF)V"
            (dex-add-float (dex-iget r "~RectF;" "left" "F")
              (dex-iget (java-field "inset") "~RectF;" "left" "F"))
            (dex-add-float (dex-iget r "~RectF;" "top" "F")
              (dex-iget (java-field "inset") "~RectF;" "top" "F"))
            (dex-sub-float (dex-iget r "~RectF;" "right" "F")
              (dex-iget (java-field "inset") "~RectF;" "right" "F"))
            (dex-sub-float (dex-iget r "~RectF;" "bottom" "F")
              (dex-iget (java-field "inset") "~RectF;" "bottom" "F")))
          (when (and
                  (dex-if-ltz (dex-cmpg-float
                                (dex-invoke-virtual (java-field "innerRect") "~RectF;" "width" "()F") w))
                  (dex-if-ltz (dex-cmpg-float
                                (dex-invoke-virtual (java-field "innerRect") "~RectF;" "height" "()F") h)))
            (if (dex-if-nez (java-field "innerRadii"))
              (dex-invoke-virtual (java-field "path") "~Path;" "addRoundRect" "(~RectF;[F~Path$Direction;)V"
                (java-field "innerRect") (java-field "innerRadii")
                (dex-sget-object "~Path$Direction;" "CCW" "~Path$Direction;"))
              (dex-invoke-virtual (java-field "path") "~Path;" "addRect" "(~RectF;~Path$Direction;)V"
                (java-field "innerRect") (dex-sget-object "~Path$Direction;" "CCW" "~Path$Direction;"))))))))
  (:method "clone" "()~RoundRectShape;" () (:public)
    (let ((s (dex-check-cast :self (dex-invoke-super this "~RectShape;" "clone" "()~RectShape;"))))
      (dex-iput-object s :self "path" "~Path;" (java-new "~Path;" "(~Path;)V" (java-field "path")))
      (java-return s)))
  (:bridge "clone" "()~RectShape;" "()~RoundRectShape;")
  (:bridge "clone" "()~Shape;" "()~RoundRectShape;")
  (:bridge "clone" "()~Object;" "()~RoundRectShape;"))
(java-class "~Shape;"
  (:super "~Object;" :interfaces ("Ljava/lang/Cloneable;") :access (:public :abstract) :source t)
  (:fields "F" (:private) "width" "height")
  (:super-init "()V" ())
  (:get "getWidth" "width" (:public :final))
  (:get "getHeight" "height" (:public :final))
  (:method "draw" "(~Canvas;~Paint;)V" (canvas paint) (:public :abstract))
  (:method "resize" "(FF)V" (width height) (:public :final)
    (when (dex-if-ltz (dex-cmpg-float width (dex-int-to-float 0))) (setq width (dex-int-to-float 0)))
    (when (dex-if-ltz (dex-cmpg-float height (dex-int-to-float 0))) (setq height (dex-int-to-float 0)))
    (when (or
            (dex-if-nez (dex-cmpl-float (java-field "width") width))
            (dex-if-nez (dex-cmpl-float (java-field "height") height)))
      (progn
        (java-set-field "width" width)
        (java-set-field "height" height)
        (java-self "onResize" this width height))))
  (:method "hasAlpha" "()Z" () (:public) (java-return 1))
  (:method "onResize" "(FF)V" (width height) (:protected))
  (:method "getOutline" "(~Outline;)V" (outline) (:public))
  (:method "clone" "()~Shape;" () (:public)
    (java-return (dex-check-cast :self (dex-invoke-super this "~Object;" "clone" "()~Object;"))))
  (:bridge "clone" "()~Object;" "()~Shape;"))
(java-class "~Font;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "handle" "I" (:private :final))
  (:field "style" "~FontStyle;" (:private :final))
  (:field "path" "~String;" (:private :final))
  (:method "<init>" "(I~FontStyle;~String;)V" (handle style path) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "handle" handle)
    (java-set-field "style" style)
    (java-set-field "path" path))
  (:get "handle" "handle")
  (:get "getStyle" "style")
  (:method "getFile" "()~File;" () (:public)
    (java-return (if (dex-if-nez (java-field "path")) (java-new "~File;" "(~String;)V" (java-field "path")) 0)))
  (:method "getTtcIndex" "()I" () (:public) (java-return 0))
  (:method "getAxes" "()[~FontVariationAxis;" () (:public) (java-return 0))
  (:method "getLocaleList" "()[~Locale;" () (:public) (java-return (dex-new-array "[~Locale;" 0)))
  (:method "spill" "([B)~String;" (data) (:public :static)
    (dex-try
      (let ((name (java-string
                    ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;"
                                  (dex-invoke-static "~Arrays;" "hashCode" "([B)I" data))) "-"
                    ("I" (dex-array-length data)) ".ttf")))
        (let ((f (java-new "~File;" "(~File;~String;)V" (dex-invoke-static "~Main;" "dataRoot" "()~File;")
                   (java-string "fonts/" ("~String;" name)))))
          (when (not (dex-if-nez (dex-invoke-virtual f "~File;" "isFile" "()Z")))
            (progn
              (dex-invoke-virtual (dex-invoke-virtual f "~File;" "getParentFile" "()~File;") "~File;" "mkdirs"
                "()Z")
              (dex-invoke-static "~Files;" "write" "(Ljava/nio/file/Path;[B[~OpenOption;)Ljava/nio/file/Path;"
                (dex-invoke-virtual f "~File;" "toPath" "()Ljava/nio/file/Path;") data
                (java-array "[~OpenOption;"))))
          (java-return (dex-invoke-virtual f "~File;" "getPath" "()~String;"))))
      (:catch ("~IOException;") e (java-return 0)))))
(java-class "~Font$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~Font;")
  (:field "path" "~String;" (:private))
  (:fields "I" (:private) "index" "weight" "slant")
  (:method "<init>" "(~File;)V" (path) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" 400)
    (java-set-field "slant" 0)
    (java-set-field "path" (dex-invoke-virtual path "~File;" "getPath" "()~String;")))
  (:method "<init>" "(Landroid/os/ParcelFileDescriptor;)V" (fd) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" 400)
    (java-set-field "slant" 0)
    (let ((data 0))
      (dex-try
        (setq data (dex-invoke-virtual
                     (java-new "~FileInputStream;" "(~FileDescriptor;)V"
                       (dex-invoke-virtual fd "Landroid/os/ParcelFileDescriptor;" "getFileDescriptor"
                         "()~FileDescriptor;")) "~FileInputStream;" "readAllBytes" "()[B"))
        (:catch ("~IOException;") e (setq data (dex-new-array "[B" 0))))
      (java-set-field "path" (dex-invoke-static "~Font;" "spill" "([B)~String;" data))))
  (:method "<init>" "(~ByteBuffer;)V" (buffer) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" 400)
    (java-set-field "slant" 0)
    (let ((b (dex-new-array "[B" (dex-invoke-virtual buffer "~ByteBuffer;" "remaining" "()I"))))
      (dex-invoke-virtual (dex-invoke-virtual buffer "~ByteBuffer;" "duplicate" "()~ByteBuffer;")
        "~ByteBuffer;" "get" "([B)~ByteBuffer;" b)
      (java-set-field "path" (dex-invoke-static "~Font;" "spill" "([B)~String;" b))))
  (:method "<init>" "(~AssetManager;~String;)V" (am path) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" 400)
    (java-set-field "slant" 0)
    (java-set-field "path" (dex-invoke-static "~Font;" "spill" "([B)~String;"
                             (dex-invoke-static "~Apk;" "read" "(~String;)[B"
                               (java-string "assets/" ("~String;" path))))))
  (:method "<init>" "(~Resources;I)V" (res res-id) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" 400)
    (java-set-field "slant" 0)
    (let ((v (java-new "~TypedValue;" "()V")))
      (dex-invoke-virtual res "~Resources;" "getValue" "(I~TypedValue;Z)V" res-id v 1)
      (let ((data (if (dex-if-nez (dex-iget-object v "~TypedValue;" "string" "~CharSequence;"))
                    (dex-invoke-static "~Apk;" "read" "(~String;)[B"
                      (dex-invoke-interface (dex-iget-object v "~TypedValue;" "string" "~CharSequence;")
                        "~CharSequence;" "toString" "()~String;"))
                    0)))
        (when (dex-if-eqz data)
          (dex-throw (java-new "~IOException;" "(~String;)V"
                       (java-string "Font resource #0x"
                         ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" res-id))
                         " not found"))))
        (java-set-field "path" (dex-invoke-static "~Font;" "spill" "([B)~String;" data)))))
  (:method "<init>" "(~Font;)V" (font) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" 400)
    (java-set-field "slant" 0)
    (java-set-field "path" (dex-iget-object font "~Font;" "path" "~String;"))
    (java-set-field "weight" (dex-invoke-virtual (dex-iget-object font "~Font;" "style" "~FontStyle;")
                               "~FontStyle;" "getWeight" "()I"))
    (java-set-field "slant" (dex-invoke-virtual (dex-iget-object font "~Font;" "style" "~FontStyle;")
                              "~FontStyle;" "getSlant" "()I")))
  (:method "setWeight" "(I)~Font$Builder;" (weight) (:public)
    (java-set-field "weight" weight)
    (java-return this))
  (:method "setSlant" "(I)~Font$Builder;" (slant) (:public) (java-set-field "slant" slant) (java-return this))
  (:method "setTtcIndex" "(I)~Font$Builder;" (ttc-index) (:public)
    (java-set-field "index" ttc-index)
    (java-return this))
  (:method "setFontVariationSettings" "(~String;)~Font$Builder;" (settings) (:public) (java-return this))
  (:method "setFontVariationSettings" "([~FontVariationAxis;)~Font$Builder;" (axes) (:public)
    (java-return this))
  (:method "build" "()~Font;" () (:public)
    (let ((h (if (dex-if-nez (java-field "path"))
               (dex-invoke-static "~Text;" "loadFont" "(~String;I)I" (java-field "path") (java-field "index"))
               0)))
      (when (dex-if-eqz h)
        (dex-throw (java-new "~IOException;" "(~String;)V"
                     (java-string "Failed to read font contents: " ("~String;" (java-field "path"))))))
      (java-return (java-new "~Font;" "(I~FontStyle;~String;)V" h
                     (java-new "~FontStyle;" "(II)V" (java-field "weight") (java-field "slant"))
                     (java-field "path"))))))
(java-class "~FontFamily;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "fonts" "~ArrayList;" (:private :final))
  (:method "<init>" "(~ArrayList;)V" (fonts) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "fonts" fonts))
  (:method "getFont" "(I)~Font;" (index) (:public)
    (java-return (if (dex-if-lt index (dex-invoke-virtual (java-field "fonts") "~ArrayList;" "size" "()I"))
                   (dex-check-cast "~Font;" (dex-invoke-virtual (java-field "fonts") "~ArrayList;" "get"
                                              "(I)~Object;" index))
                   0)))
  (:method "getSize" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "fonts") "~ArrayList;" "size" "()I"))))
(java-class "~FontFamily$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~FontFamily;")
  (:field "fonts" "~ArrayList;" (:private :final))
  (:method "<init>" "(~Font;)V" (font) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "fonts" (java-new "~ArrayList;" "()V"))
    (dex-invoke-virtual (java-field "fonts") "~ArrayList;" "add" "(~Object;)Z" font))
  (:method "addFont" "(~Font;)~FontFamily$Builder;" (font) (:public)
    (dex-invoke-virtual (java-field "fonts") "~ArrayList;" "add" "(~Object;)Z" font)
    (java-return this))
  (:method "build" "()~FontFamily;" () (:public)
    (java-return (java-new "~FontFamily;" "(~ArrayList;)V" (java-field "fonts")))))
(java-class "~FontStyle;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("FONT_WEIGHT_MIN" 1) ("FONT_WEIGHT_THIN" 100) ("FONT_WEIGHT_EXTRA_LIGHT" 200)
    ("FONT_WEIGHT_LIGHT" 300) ("FONT_WEIGHT_NORMAL" 400) ("FONT_WEIGHT_MEDIUM" 500)
    ("FONT_WEIGHT_SEMI_BOLD" 600) ("FONT_WEIGHT_BOLD" 700) ("FONT_WEIGHT_EXTRA_BOLD" 800)
    ("FONT_WEIGHT_BLACK" 900) ("FONT_WEIGHT_MAX" 1000) ("FONT_SLANT_UPRIGHT" 0) ("FONT_SLANT_ITALIC" 1))
  (:fields "I" (:private :final) "weight" "slant")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(II)V" (java-sget "FONT_WEIGHT_NORMAL")
      (java-sget "FONT_SLANT_UPRIGHT")))
  (:method "<init>" "(II)V" (weight slant) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "weight" weight)
    (java-set-field "slant" slant))
  (:get "getWeight" "weight")
  (:get "getSlant" "slant")
  (:method "getMatchScore" "(~FontStyle;)I" (o) (:public)
    (java-return (dex-add-int
                   (dex-div-int
                     (dex-invoke-static "~Math;" "abs" "(I)I"
                       (dex-sub-int (java-field "weight") (dex-iget o :self "weight" "I"))) 100)
                   (if (dex-if-eq (java-field "slant") (dex-iget o :self "slant" "I")) 0 2))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((s 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance s :self o)
                              (dex-if-eq (dex-iget s :self "weight" "I") (java-field "weight")))
                            (dex-if-eq (dex-iget s :self "slant" "I") (java-field "slant"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int (dex-mul-int (java-field "weight") 2) (java-field "slant")))))
(java-class "~FontVariationAxis;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "tag" "~String;" (:private :final))
  (:field "value" "F" (:private :final))
  (:method "<init>" "(~String;F)V" (tag-string style-value) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "tag" tag-string)
    (java-set-field "value" style-value))
  (:get "getTag" "tag")
  (:get "getStyleValue" "value")
  (:method "fromFontVariationSettings" "(~String;)[~FontVariationAxis;" (settings) (:public :static)
    (java-return (dex-new-array "[~FontVariationAxis;" 0)))
  (:method "toFontVariationSettings" "([~FontVariationAxis;)~String;" (axes) (:public :static)
    (java-return (dex-const-string "")))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "'" ("~String;" (java-field "tag")) "' " ("F" (java-field "value"))))))
(java-class "~PdfDocument;"
  (:super "~Object;" :access (:public) :source t)
  (:field "pages" "~List;" (:private :final))
  (:field "pdf" "~Pdf;" (:private :final))
  (:field "current" "~PdfDocument$Page;" (:private))
  (:field "closed" "Z" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "pages" (java-new "~ArrayList;" "()V"))
    (java-set-field "pdf" (java-new "~Pdf;" "()V")))
  (:method "startPage" "(~PdfDocument$PageInfo;)~PdfDocument$Page;" (page-info) (:public)
    (when (dex-if-nez (java-field "closed"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V" (dex-const-string "document is closed!"))))
    (when (dex-if-nez (java-field "current"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Previous page not finished!"))))
    (when (dex-if-eqz page-info)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "page cannot be null"))))
    (java-return (let ((%value-1 (java-new "~PdfDocument$Page;" "(~PdfDocument$PageInfo;)V" page-info)))
                   (java-set-field "current" %value-1)
                   %value-1)))
  (:method "finishPage" "(~PdfDocument$Page;)V" (page) (:public)
    (when (dex-if-nez (java-field "closed"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V" (dex-const-string "document is closed!"))))
    (when (dex-if-eqz page)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "page cannot be null"))))
    (when (dex-if-ne page (java-field "current"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V" (dex-const-string "invalid page"))))
    (when (dex-if-nez (dex-iget-boolean page "~PdfDocument$Page;" "finished" "Z"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V" (dex-const-string "page already finished"))))
    (dex-iput-boolean page "~PdfDocument$Page;" "finished" "Z" 1)
    (dex-invoke-virtual (java-field "pdf") "~Pdf;" "addPage" "(~DisplayList;II)V"
      (dex-iget-object page "~PdfDocument$Page;" "list" "~DisplayList;")
      (dex-iget (dex-iget-object page "~PdfDocument$Page;" "info" "~PdfDocument$PageInfo;")
        "~PdfDocument$PageInfo;" "width" "I")
      (dex-iget (dex-iget-object page "~PdfDocument$Page;" "info" "~PdfDocument$PageInfo;")
        "~PdfDocument$PageInfo;" "height" "I"))
    (dex-invoke-interface (java-field "pages") "~List;" "add" "(~Object;)Z"
      (dex-iget-object page "~PdfDocument$Page;" "info" "~PdfDocument$PageInfo;"))
    (java-set-field "current" 0))
  (:method "writeTo" "(~OutputStream;)V" (out) (:public)
    (when (dex-if-nez (java-field "closed"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V" (dex-const-string "document is closed!"))))
    (when (dex-if-nez (java-field "current"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Current page not finished!"))))
    (when (dex-if-eqz out)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "out cannot be null!"))))
    (dex-invoke-virtual (java-field "pdf") "~Pdf;" "writeTo" "(~OutputStream;)V" out))
  (:method "getPages" "()~List;" () (:public)
    (java-return (dex-invoke-static "~Collections;" "unmodifiableList" "(~List;)~List;" (java-field "pages"))))
  (:method "close" "()V" () (:public) (java-set-field "closed" 1) (java-set-field "current" 0)))
(java-class "~PdfDocument$Page;"
  (:super "~Object;" :access (:public :static) :source t :outer "~PdfDocument;")
  (:field "info" "~PdfDocument$PageInfo;" (:private :final))
  (:field "list" "~DisplayList;" (:private :final))
  (:field "canvas" "~Canvas;" (:private :final))
  (:field "finished" "Z" (:private))
  (:method "<init>" "(~PdfDocument$PageInfo;)V" (info) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "list" (java-new "~DisplayList;" "()V"))
    (java-set-field "info" info)
    (java-set-field "canvas" (java-new "~PdfDocument$PageCanvas;" "(~DisplayList;II)V" (java-field "list")
                               (dex-iget info "~PdfDocument$PageInfo;" "width" "I")
                               (dex-iget info "~PdfDocument$PageInfo;" "height" "I"))))
  (:get "getCanvas" "canvas")
  (:get "getInfo" "info"))
(java-class "~PdfDocument$PageCanvas;"
  (:super "~Canvas;" :access (:private :static :final) :source t :outer "~PdfDocument;")
  (:super-init "(~DisplayList;II)V" (list width height) (:constructor)))
(java-class "~PdfDocument$PageInfo;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PdfDocument;")
  (:fields "I" (:private :final) "width" "height" "number")
  (:field "content" "~Rect;" (:private))
  (:method "<init>" "(III)V" (width height number) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "number" number)
    (java-set-field "content" (java-new "~Rect;" "(IIII)V" 0 0 width height)))
  (:get "getPageWidth" "width")
  (:get "getPageHeight" "height")
  (:get "getContentRect" "content")
  (:get "getPageNumber" "number"))
(java-class "~PdfDocument$PageInfo$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PdfDocument$PageInfo;")
  (:field "info" "~PdfDocument$PageInfo;" (:private :final))
  (:method "<init>" "(III)V" (page-width page-height page-number) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-lez page-width)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "page width must be positive"))))
    (when (dex-if-lez page-height)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "page width must be positive"))))
    (when (dex-if-ltz page-number)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "pageNumber must be non negative"))))
    (java-set-field "info" (java-new "~PdfDocument$PageInfo;" "(III)V" page-width page-height page-number)))
  (:method "setContentRect" "(~Rect;)~PdfDocument$PageInfo$Builder;" (content-rect) (:public)
    (when (and
            (dex-if-nez content-rect)
            (or
              (or
                (or
                  (dex-if-ltz (dex-iget content-rect "~Rect;" "left" "I"))
                  (dex-if-ltz (dex-iget content-rect "~Rect;" "top" "I")))
                (dex-if-gt (dex-iget content-rect "~Rect;" "right" "I")
                  (dex-iget (java-field "info") "~PdfDocument$PageInfo;" "width" "I")))
              (dex-if-gt (dex-iget content-rect "~Rect;" "bottom" "I")
                (dex-iget (java-field "info") "~PdfDocument$PageInfo;" "height" "I"))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "contentRect does not fit the page"))))
    (let* ((%object-1 (java-field "info")))
      (dex-iput-object %object-1 "~PdfDocument$PageInfo;" "content" "~Rect;" content-rect))
    (java-return this))
  (:method "create" "()~PdfDocument$PageInfo;" () (:public)
    (when (dex-if-eqz (dex-iget-object (java-field "info") "~PdfDocument$PageInfo;" "content" "~Rect;"))
      (let* ((%object-1 (java-field "info")))
        (dex-iput-object %object-1 "~PdfDocument$PageInfo;" "content" "~Rect;"
          (java-new "~Rect;" "(IIII)V" 0 0 (dex-iget (java-field "info") "~PdfDocument$PageInfo;" "width" "I")
            (dex-iget (java-field "info") "~PdfDocument$PageInfo;" "height" "I")))))
    (java-return (java-field "info"))))
(java-class "~LineBreakConfig;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("LINE_BREAK_STYLE_NONE" 0) ("LINE_BREAK_STYLE_LOOSE" 1) ("LINE_BREAK_STYLE_NORMAL" 2)
    ("LINE_BREAK_STYLE_STRICT" 3) ("LINE_BREAK_STYLE_AUTO" 5) ("LINE_BREAK_STYLE_UNSPECIFIED" -1)
    ("LINE_BREAK_WORD_STYLE_NONE" 0) ("LINE_BREAK_WORD_STYLE_PHRASE" 1) ("LINE_BREAK_WORD_STYLE_AUTO" 2)
    ("LINE_BREAK_WORD_STYLE_UNSPECIFIED" -1) ("HYPHENATION_UNSPECIFIED" -1) ("HYPHENATION_DISABLED" 0)
    ("HYPHENATION_ENABLED" 1))
  (:field "NONE" "~LineBreakConfig;" (:public :static :final))
  (:fields "I" (:private :final) "style" "wordStyle")
  (:method "<init>" "(II)V" (style word-style) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "style" style)
    (java-set-field "wordStyle" word-style))
  (:get "getLineBreakStyle" "style")
  (:get "getLineBreakWordStyle" "wordStyle")
  (:method "getHyphenation" "()I" () (:public) (java-return (java-sget "HYPHENATION_UNSPECIFIED")))
  (:method "merge" "(~LineBreakConfig;)~LineBreakConfig;" (config) (:public)
    (java-return (if (dex-if-nez config) config this)))
  (:method "getLineBreakConfig" "(II)~LineBreakConfig;" (line-break-style line-break-word-style)
      (:public :static)
    (java-return (java-new :self "(II)V" line-break-style line-break-word-style)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NONE"
      :self (java-new :self "(II)V" (java-sget "LINE_BREAK_STYLE_NONE")
              (java-sget "LINE_BREAK_WORD_STYLE_NONE")))))
(java-class "~LineBreakConfig$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~LineBreakConfig;")
  (:fields "I" (:private) "style" "wordStyle")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "style" (dex-sget "~LineBreakConfig;" "LINE_BREAK_STYLE_UNSPECIFIED" "I"))
    (java-set-field "wordStyle" (dex-sget "~LineBreakConfig;" "LINE_BREAK_WORD_STYLE_UNSPECIFIED" "I")))
  (:method "merge" "(~LineBreakConfig;)~LineBreakConfig$Builder;" (config) (:public)
    (java-set-field "style" (dex-iget config "~LineBreakConfig;" "style" "I"))
    (java-set-field "wordStyle" (dex-iget config "~LineBreakConfig;" "wordStyle" "I"))
    (java-return this))
  (:method "setLineBreakStyle" "(I)~LineBreakConfig$Builder;" (line-break-style) (:public)
    (java-set-field "style" line-break-style)
    (java-return this))
  (:method "setLineBreakWordStyle" "(I)~LineBreakConfig$Builder;" (line-break-word-style) (:public)
    (java-set-field "wordStyle" line-break-word-style)
    (java-return this))
  (:method "setHyphenation" "(I)~LineBreakConfig$Builder;" (hyphenation) (:public) (java-return this))
  (:method "build" "()~LineBreakConfig;" () (:public)
    (java-return (java-new "~LineBreakConfig;" "(II)V" (java-field "style") (java-field "wordStyle")))))
(java-class "~MeasuredText;"
  (:super "~Object;" :access (:public) :source t)
  (:field "text" "[C" (:private :final))
  (:field "advances" "[F" (:private :final))
  (:method "<init>" "([C[F)V" (text advances) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "text" text)
    (java-set-field "advances" advances))
  (:get "text" "text")
  (:method "getWidth" "(II)F" (start end) (:public)
    (let ((w (dex-int-to-float 0)))
      (let* ((i start))
        (java-loop ((dex-if-lt i end) (setq i (dex-add-int i 1)))
          (setq w (dex-add-float w (dex-aget (java-field "advances") i)))))
      (java-return w)))
  (:method "getCharWidthAt" "(I)F" (offset) (:public) (java-return (dex-aget (java-field "advances") offset)))
  (:method "getBounds" "(II~Rect;)V" (start end rect) (:public)
    (dex-invoke-virtual rect "~Rect;" "set" "(IIII)V" 0 0
      (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                           (dex-float-to-double (java-self "getWidth" this start end)))) 0))
  (:method "getFontMetricsInt" "(II~Paint$FontMetricsInt;)V" (start end out-metrics) (:public)))
(java-class "~MeasuredText$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~MeasuredText;")
  (:field "text" "[C" (:private :final))
  (:field "advances" "[F" (:private :final))
  (:field "at" "I" (:private))
  (:method "<init>" "([C)V" (text) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "text" text)
    (java-set-field "advances" (dex-new-array "[F" (dex-array-length text))))
  (:method "<init>" "(~MeasuredText;)V" (text) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "text" (dex-iget-object text "~MeasuredText;" "text" "[C"))
    (java-set-field "advances"
      (dex-check-cast "[F" (dex-invoke-virtual (dex-iget-object text "~MeasuredText;" "advances" "[F") "[F"
                             "clone" "()~Object;"))))
  (:method "appendStyleRun" "(~Paint;IZ)~MeasuredText$Builder;" (paint length is-rtl) (:public)
    (java-return (dex-invoke-virtual this :self "appendStyleRun"
                   "(~Paint;~LineBreakConfig;IZ)~MeasuredText$Builder;" paint 0 length is-rtl)))
  (:method "appendStyleRun" "(~Paint;~LineBreakConfig;IZ)~MeasuredText$Builder;" (paint config length is-rtl)
      (:public)
    (dex-invoke-virtual paint "~Paint;" "getTextRunAdvances" "([CIIIIZ[FI)F" (java-field "text")
      (java-field "at") length (java-field "at") length is-rtl (java-field "advances") (java-field "at"))
    (java-set-field "at" (dex-add-int (java-field "at") length))
    (java-return this))
  (:method "appendReplacementRun" "(~Paint;IF)~MeasuredText$Builder;" (paint length width) (:public)
    (when (dex-if-gtz length)
      (let* ((%array-1 (java-field "advances")) (%index-2 (java-field "at")))
        (dex-aput %array-1 %index-2 width)))
    (java-set-field "at" (dex-add-int (java-field "at") length))
    (java-return this))
  (:method "setComputeHyphenation" "(Z)~MeasuredText$Builder;" (compute-hyphenation) (:public)
    (java-return this))
  (:method "setComputeHyphenation" "(I)~MeasuredText$Builder;" (mode) (:public) (java-return this))
  (:method "setComputeLayout" "(Z)~MeasuredText$Builder;" (compute-layout) (:public) (java-return this))
  (:method "build" "()~MeasuredText;" () (:public)
    (java-return (java-new "~MeasuredText;" "([C[F)V" (java-field "text") (java-field "advances")))))
