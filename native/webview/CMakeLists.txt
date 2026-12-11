cmake_minimum_required(VERSION 3.21)
project(MiharchyWebView LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Qt6 REQUIRED COMPONENTS Widgets WebEngineWidgets)
qt_standard_project_setup(REQUIRES 6.5)

# miharchy-webview <url>: a login window for a source (#98). Its own project, so the page view builds without WebEngine.
qt_add_executable(miharchy-webview main.cpp)
target_link_libraries(miharchy-webview PRIVATE Qt6::Widgets Qt6::WebEngineWidgets)
