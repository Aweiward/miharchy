cmake_minimum_required(VERSION 3.21)
project(MiharchyRecorder LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Qt6 REQUIRED COMPONENTS Quick QuickPrivate)
qt_standard_project_setup(REQUIRES 6.5)
qt_add_qml_module(miharchyrecorder URI MiharchyRecorder VERSION 1.0 SHARED PLUGIN_TARGET miharchyrecorder
  OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/MiharchyRecorder SOURCES recorder.h)
target_link_libraries(miharchyrecorder PRIVATE Qt6::Quick Qt6::QuickPrivate)
