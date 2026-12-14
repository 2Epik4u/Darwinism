add_executable(darwinism-activity-monitor
    src/main.cpp
    src/Sampler.cpp
    src/Monitor.cpp
    data/art.qrc)
darwinism_app(darwinism-activity-monitor)
install(FILES data/darwinism-activity-monitor.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
