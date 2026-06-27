# AutoValue annotation processor classes not needed at runtime (MediaPipe uses AutoValue)
-dontwarn javax.lang.model.SourceVersion
-dontwarn javax.lang.model.element.Element
-dontwarn javax.lang.model.element.ElementKind
-dontwarn javax.lang.model.type.TypeMirror
-dontwarn javax.lang.model.type.TypeVisitor
-dontwarn javax.lang.model.util.SimpleTypeVisitor8

# MediaPipe proto classes referenced but not needed at runtime
-dontwarn com.google.mediapipe.proto.CalculatorProfileProto$CalculatorProfile
-dontwarn com.google.mediapipe.proto.GraphTemplateProto$CalculatorGraphTemplate

# Keep MediaPipe classes
-keep class com.google.mediapipe.** { *; }

# Keep TFLite classes
-keep class org.tensorflow.lite.** { *; }
