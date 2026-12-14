add_library(darwinism-aqua STATIC
    src/AquaTheme.cpp
    src/AquaPaint.cpp
    src/AquaStyle.cpp
    src/AquaWindow.cpp
    src/AquaWidgets.cpp
    src/AquaApp.cpp
    src/AquaPopUp.cpp
    src/AquaArt.cpp
    src/AquaFileDialog.cpp
)
qt_add_resources(darwinism-aqua "aqua-caption" PREFIX "/aqua" BASE data FILES
    data/caption/close-disabled.png
    data/caption/close-disabled@2x.png
    data/caption/close-hover.png
    data/caption/close-hover@2x.png
    data/caption/close-inactive.png
    data/caption/close-inactive@2x.png
    data/caption/close-normal.png
    data/caption/close-normal@2x.png
    data/caption/close-pressed.png
    data/caption/close-pressed@2x.png
    data/caption/fullscreen.png
    data/caption/fullscreen@2x.png
    data/caption/maximize-disabled.png
    data/caption/maximize-disabled@2x.png
    data/caption/maximize-hover.png
    data/caption/maximize-hover@2x.png
    data/caption/maximize-inactive.png
    data/caption/maximize-inactive@2x.png
    data/caption/maximize-normal.png
    data/caption/maximize-normal@2x.png
    data/caption/maximize-pressed.png
    data/caption/maximize-pressed@2x.png
    data/caption/minimize-disabled.png
    data/caption/minimize-disabled@2x.png
    data/caption/minimize-hover.png
    data/caption/minimize-hover@2x.png
    data/caption/minimize-inactive.png
    data/caption/minimize-inactive@2x.png
    data/caption/minimize-normal.png
    data/caption/minimize-normal@2x.png
    data/caption/minimize-pressed.png
    data/caption/minimize-pressed@2x.png
    data/caption/dark/close-disabled.png
    data/caption/dark/close-disabled@2x.png
    data/caption/dark/close-hover.png
    data/caption/dark/close-hover@2x.png
    data/caption/dark/close-inactive.png
    data/caption/dark/close-inactive@2x.png
    data/caption/dark/close-normal.png
    data/caption/dark/close-normal@2x.png
    data/caption/dark/close-pressed.png
    data/caption/dark/close-pressed@2x.png
    data/caption/dark/fullscreen.png
    data/caption/dark/fullscreen@2x.png
    data/caption/dark/maximize-disabled.png
    data/caption/dark/maximize-disabled@2x.png
    data/caption/dark/maximize-hover.png
    data/caption/dark/maximize-hover@2x.png
    data/caption/dark/maximize-inactive.png
    data/caption/dark/maximize-inactive@2x.png
    data/caption/dark/maximize-normal.png
    data/caption/dark/maximize-normal@2x.png
    data/caption/dark/maximize-pressed.png
    data/caption/dark/maximize-pressed@2x.png
    data/caption/dark/minimize-disabled.png
    data/caption/dark/minimize-disabled@2x.png
    data/caption/dark/minimize-hover.png
    data/caption/dark/minimize-hover@2x.png
    data/caption/dark/minimize-inactive.png
    data/caption/dark/minimize-inactive@2x.png
    data/caption/dark/minimize-normal.png
    data/caption/dark/minimize-normal@2x.png
    data/caption/dark/minimize-pressed.png
    data/caption/dark/minimize-pressed@2x.png
)
target_include_directories(darwinism-aqua PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(darwinism-aqua PUBLIC Qt6::Widgets Qt6::Network)
target_compile_definitions(darwinism-aqua PRIVATE QT_NO_CAST_FROM_ASCII)
if(TARGET Qt6::DBus)
    target_sources(darwinism-aqua PRIVATE src/DBusMenuExporter.cpp)
    target_compile_definitions(darwinism-aqua PUBLIC HAVE_DBUS)
    target_link_libraries(darwinism-aqua PUBLIC Qt6::DBus)
endif()
if(PkgConfig_FOUND)
    pkg_check_modules(WAYLAND_CLIENT QUIET IMPORTED_TARGET wayland-client)
endif()
find_program(WAYLAND_SCANNER wayland-scanner)
if(TARGET Qt6::DBus AND TARGET Qt6::GuiPrivate AND WAYLAND_CLIENT_FOUND AND WAYLAND_SCANNER)
    set(APPMENU_XML ${CMAKE_CURRENT_SOURCE_DIR}/protocols/appmenu.xml)
    set(APPMENU_H ${CMAKE_CURRENT_BINARY_DIR}/wayland-appmenu-client-protocol.h)
    set(APPMENU_C ${CMAKE_CURRENT_BINARY_DIR}/wayland-appmenu-protocol.c)
    add_custom_command(OUTPUT ${APPMENU_H} COMMAND ${WAYLAND_SCANNER} client-header ${APPMENU_XML} ${APPMENU_H} DEPENDS ${APPMENU_XML})
    add_custom_command(OUTPUT ${APPMENU_C} COMMAND ${WAYLAND_SCANNER} private-code ${APPMENU_XML} ${APPMENU_C} DEPENDS ${APPMENU_XML})
    enable_language(C)
    set(TOPLEVEL_XML ${CMAKE_CURRENT_SOURCE_DIR}/protocols/wlr-foreign-toplevel-management-unstable-v1.xml)
    set(TOPLEVEL_H ${CMAKE_CURRENT_BINARY_DIR}/wayland-wlr-foreign-toplevel-client-protocol.h)
    set(TOPLEVEL_C ${CMAKE_CURRENT_BINARY_DIR}/wayland-wlr-foreign-toplevel-protocol.c)
    add_custom_command(OUTPUT ${TOPLEVEL_H} COMMAND ${WAYLAND_SCANNER} client-header ${TOPLEVEL_XML} ${TOPLEVEL_H} DEPENDS ${TOPLEVEL_XML})
    add_custom_command(OUTPUT ${TOPLEVEL_C} COMMAND ${WAYLAND_SCANNER} private-code ${TOPLEVEL_XML} ${TOPLEVEL_C} DEPENDS ${TOPLEVEL_XML})
    target_sources(darwinism-aqua PRIVATE src/WaylandAppMenu.cpp ${APPMENU_H} ${APPMENU_C}
                   src/WaylandToplevels.cpp ${TOPLEVEL_H} ${TOPLEVEL_C})
    target_include_directories(darwinism-aqua PRIVATE ${CMAKE_CURRENT_BINARY_DIR})
    target_compile_definitions(darwinism-aqua PUBLIC HAVE_WAYLAND_APPMENU)
    target_link_libraries(darwinism-aqua PUBLIC Qt6::GuiPrivate PkgConfig::WAYLAND_CLIENT)
else()
    message(STATUS "Wayland top-bar menus off: install qt6-base-private-dev, libwayland-dev and libwayland-bin")
endif()
set_target_properties(darwinism-aqua PROPERTIES POSITION_INDEPENDENT_CODE ON)
