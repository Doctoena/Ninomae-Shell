# The picture tests' renderer (compare.sh builds and runs it). Not part of the plugin
cmake_minimum_required(VERSION 3.19)
project(ninomae-blobs-tests LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(QT_NO_PRIVATE_MODULE_WARNING ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui GuiPrivate Qml Quick)
qt_standard_project_setup(REQUIRES 6.9)
qt_add_executable(render render.cpp)
target_compile_definitions(render PRIVATE SCENES="${CMAKE_CURRENT_SOURCE_DIR}/scenes.qml")
target_link_libraries(render PRIVATE Qt::Core Qt::Gui Qt::GuiPrivate Qt::Qml Qt::Quick ${CMAKE_DL_LIBS})
set_target_properties(render PROPERTIES ENABLE_EXPORTS ON) # Its clock_gettime stands in for libc's
