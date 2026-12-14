pkg_check_modules(POPPLER REQUIRED IMPORTED_TARGET poppler-qt6)
find_package(Qt6 REQUIRED COMPONENTS PrintSupport Concurrent)
add_executable(darwinism-preview
    src/main.cpp
    src/Converter.cpp
    src/PageView.cpp
    src/PreviewWindow.cpp
    data/art.qrc)
darwinism_app(darwinism-preview)
target_link_libraries(darwinism-preview PRIVATE PkgConfig::POPPLER Qt6::PrintSupport Qt6::Concurrent)
install(FILES data/darwinism-preview.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
