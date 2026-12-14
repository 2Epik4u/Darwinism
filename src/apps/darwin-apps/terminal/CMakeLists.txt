find_package(PkgConfig REQUIRED)
pkg_check_modules(VTERM REQUIRED IMPORTED_TARGET vterm)
find_package(Qt6 REQUIRED COMPONENTS PrintSupport)

add_executable(darwinism-terminal
    src/main.cpp
    src/Profiles.cpp
    src/TermView.cpp
    src/TermWindow.cpp
    src/Prefs.cpp)
target_link_libraries(darwinism-terminal PRIVATE PkgConfig::VTERM Qt6::PrintSupport util)
darwinism_app(darwinism-terminal)
install(FILES data/darwinism-terminal.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
