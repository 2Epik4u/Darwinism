find_package(Qt6 REQUIRED COMPONENTS PrintSupport)
add_executable(darwinism-notes
    src/main.cpp
    src/NotesApp.cpp
    ../mail/src/Store.cpp
    data/notes.qrc
    data/art.qrc)
target_include_directories(darwinism-notes PRIVATE ../mail/src)
darwinism_app(darwinism-notes)
target_link_libraries(darwinism-notes PRIVATE Qt6::PrintSupport)
install(FILES data/darwinism-notes.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
