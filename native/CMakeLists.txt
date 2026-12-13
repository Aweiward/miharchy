cmake_minimum_required(VERSION 3.21)
project(MiharchyNative LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Qt6 REQUIRED COMPONENTS Quick Network Gui GuiPrivate)
qt_standard_project_setup(REQUIRES 6.5)
find_package(PkgConfig REQUIRED)
pkg_check_modules(TJ REQUIRED IMPORTED_TARGET libturbojpeg)
pkg_check_modules(PNG REQUIRED IMPORTED_TARGET libpng)

# The Qt the module is built against, reported by NativeInfo.builtQt. Override only to test the loader's mismatch path.
set(MIHARCHY_BUILT_QT "${Qt6_VERSION}" CACHE STRING "Qt version recorded in the module")
option(MIHARCHY_ASAN "AddressSanitizer build (with the demo/stress host)" OFF)
if(MIHARCHY_ASAN)
  add_compile_options(-fsanitize=address -fno-omit-frame-pointer)
  add_link_options(-fsanitize=address)
endif()

# Lands at <build>/qml/MiharchyNative/{libMiharchyNative.so,qmldir,...}: the module the window loads by absolute path.
qt_add_qml_module(MiharchyNative URI MiharchyNative VERSION 1.0 SHARED PLUGIN_TARGET MiharchyNative
  OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/MiharchyNative
  SOURCES src/pagesurface.h src/pagesurface.cpp)
target_compile_definitions(MiharchyNative PRIVATE MIHARCHY_BUILT_QT="${MIHARCHY_BUILT_QT}")
target_link_libraries(MiharchyNative PRIVATE Qt6::Quick Qt6::Network Qt6::GuiPrivate PkgConfig::TJ PkgConfig::PNG)
target_include_directories(MiharchyNative PRIVATE src)

if(MIHARCHY_ASAN)
  add_subdirectory(demo/stress)
endif()
