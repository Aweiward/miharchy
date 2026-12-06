cmake_minimum_required(VERSION 3.21)
project(MiharchyBench LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Qt6 REQUIRED COMPONENTS Quick)
qt_standard_project_setup(REQUIRES 6.5)
qt_add_qml_module(miharchybench URI MiharchyBench VERSION 1.0 SHARED PLUGIN_TARGET miharchybench
  OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/MiharchyBench SOURCES clock.h)
target_link_libraries(miharchybench PRIVATE Qt6::Quick)
