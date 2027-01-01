cmake_minimum_required(VERSION 3.21)
project(MiharchyWebView LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 REQUIRED COMPONENTS Widgets WebEngineWidgets WebChannel)
qt_standard_project_setup(REQUIRES 6.5)

# miharchy-webview <url> | --bridge [--profile <dir>] [--allow-present]: login window (#98) and WebViews.kt bridge.
qt_add_executable(miharchy-webview main.cpp bridge.cpp bridge.h)
target_link_libraries(miharchy-webview PRIVATE Qt6::Widgets Qt6::WebEngineWidgets Qt6::WebChannel)
target_compile_options(miharchy-webview PRIVATE -Wall -Wextra)
