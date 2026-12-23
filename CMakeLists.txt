cmake_minimum_required(VERSION 3.18)

project(GLMoneyModernGUIApp LANGUAGES CXX)

set(CMAKE_INCLUDE_CURRENT_DIR ON)
set(CMAKE_AUTOMOC ON)
set(QML_IMPORT_PATH ${CMAKE_CURRENT_SOURCE_DIR}/content)

find_package(Qt6 COMPONENTS Core Gui Qml Quick QuickControls2 Sql)
qt_add_executable(GLMoneyModernGUIApp src/main.cpp src/FinanceStore.cpp src/FinanceStore.h)

qt_add_resources(GLMoneyModernGUIApp "configuration"
    PREFIX "/"
    FILES
        qtquickcontrols2.conf
)

target_link_libraries(GLMoneyModernGUIApp PRIVATE
    Qt${QT_VERSION_MAJOR}::Core
    Qt${QT_VERSION_MAJOR}::Gui
    Qt${QT_VERSION_MAJOR}::Quick
    Qt${QT_VERSION_MAJOR}::Qml
    Qt${QT_VERSION_MAJOR}::Sql
)

include(${CMAKE_CURRENT_SOURCE_DIR}/qmlmodules)
