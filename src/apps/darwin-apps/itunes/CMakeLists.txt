find_package(Qt6 REQUIRED COMPONENTS Multimedia Network)
add_executable(darwinism-itunes
    src/main.cpp
    src/Library.cpp
    src/Player.cpp
    src/Mpris.cpp
    src/Cider.cpp
    src/Lyrics.cpp
    src/Display.cpp
    src/Views.cpp
    src/StorePage.cpp
    src/ITunes.cpp
    data/art.qrc)
darwinism_app(darwinism-itunes)
target_link_libraries(darwinism-itunes PRIVATE Qt6::Multimedia Qt6::Network)
if(PkgConfig_FOUND)
    pkg_check_modules(TAGLIB QUIET IMPORTED_TARGET taglib)
endif()
if(TAGLIB_FOUND)
    target_link_libraries(darwinism-itunes PRIVATE PkgConfig::TAGLIB)
    target_compile_definitions(darwinism-itunes PRIVATE HAVE_TAGLIB)
else()
    message(STATUS "iTunes: TagLib not found; songs are named from their files (install libtag1-dev)")
endif()
install(FILES data/darwinism-itunes.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
