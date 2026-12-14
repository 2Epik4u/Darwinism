find_package(Qt6 REQUIRED COMPONENTS PrintSupport)
add_executable(darwinism-font-book
    src/main.cpp
    src/FontStore.cpp
    src/FontBook.cpp
    data/art.qrc)
darwinism_app(darwinism-font-book)
target_link_libraries(darwinism-font-book PRIVATE Qt6::PrintSupport)
if(TARGET Qt6::DBus)
    target_link_libraries(darwinism-font-book PRIVATE Qt6::DBus)
    target_compile_definitions(darwinism-font-book PRIVATE HAVE_DBUS)
endif()
install(FILES data/darwinism-font-book.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
