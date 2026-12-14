find_package(Qt6 REQUIRED COMPONENTS PrintSupport Network)
add_executable(darwinism-ical
    src/main.cpp
    src/Store.cpp
    src/Icon.cpp
    src/Views.cpp
    src/ICal.cpp
    data/ical.qrc)
darwinism_app(darwinism-ical)
target_link_libraries(darwinism-ical PRIVATE Qt6::PrintSupport Qt6::Network)
if(TARGET Qt6::DBus)
    target_link_libraries(darwinism-ical PRIVATE Qt6::DBus)
    target_compile_definitions(darwinism-ical PRIVATE HAVE_DBUS)
endif()
install(FILES data/darwinism-ical.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/darwinism-apps)
install(FILES data/darwinism-ical-helper.desktop DESTINATION ${CMAKE_INSTALL_FULL_SYSCONFDIR}/xdg/autostart)
configure_file(data/darwinism-ical-icon.service.in darwinism-ical-icon.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/darwinism-ical-icon.service data/darwinism-ical-icon.timer
        DESTINATION ${CMAKE_INSTALL_PREFIX}/lib/systemd/user)
