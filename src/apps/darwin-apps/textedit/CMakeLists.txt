find_package(Qt6 REQUIRED COMPONENTS PrintSupport)
find_package(Qt6 QUIET COMPONENTS CorePrivate)

add_executable(darwinism-textedit
    src/main.cpp
    src/TextEdit.cpp
    src/Panels.cpp
    src/Ruler.cpp
    src/Formats.cpp
    data/art.qrc)
target_link_libraries(darwinism-textedit PRIVATE Qt6::PrintSupport)
if(TARGET Qt6::GuiPrivate)
    target_link_libraries(darwinism-textedit PRIVATE Qt6::GuiPrivate)
    if(TARGET Qt6::CorePrivate)
        target_link_libraries(darwinism-textedit PRIVATE Qt6::CorePrivate)
    endif()
    target_compile_definitions(darwinism-textedit PRIVATE HAVE_QZIP)
endif()
darwinism_app(darwinism-textedit)
install(FILES data/darwinism-textedit.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
