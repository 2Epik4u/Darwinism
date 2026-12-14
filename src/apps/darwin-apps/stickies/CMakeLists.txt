find_package(Qt6 REQUIRED COMPONENTS PrintSupport)
add_executable(darwinism-stickies
    src/main.cpp
    src/Stickies.cpp)
darwinism_app(darwinism-stickies)
target_link_libraries(darwinism-stickies PRIVATE Qt6::PrintSupport)
install(FILES data/darwinism-stickies.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
