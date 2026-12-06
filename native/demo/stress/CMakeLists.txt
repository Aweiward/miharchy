# The scene-graph loss check's host: a QQuickView, so the check can set a non-persistent scene graph (QML cannot).
qt_add_executable(stress main.cpp)
target_link_libraries(stress PRIVATE Qt6::Quick)
