add_executable(darwinism-app-styles src/main.cpp)
darwinism_app(darwinism-app-styles)
install(FILES data/darwinism-app-styles.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
