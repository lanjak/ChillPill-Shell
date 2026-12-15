cmake_minimum_required(VERSION 3.16)
project(PillBackend VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core DBus Network Qml Quick)

qt_add_qml_module(PillBackend
    URI PillBackend
    VERSION 1.0
    PLUGIN_TARGET PillBackendPlugin
    SOURCES
        backend/WifiController.h
        backend/WifiController.cpp
        backend/EnterpriseTrust.h
        backend/EnterpriseTrust.cpp
        backend/WifiNetworkModel.h
        backend/WifiNetworkModel.cpp
        backend/BandwidthMonitor.h
        backend/BandwidthMonitor.cpp
        backend/BrightnessMonitor.h
        backend/BrightnessMonitor.cpp
        backend/BluetoothPairingAgent.h
        backend/BluetoothPairingAgent.cpp
        backend/BluetoothController.h
        backend/BluetoothController.cpp
        backend/BluetoothDeviceModel.h
        backend/BluetoothDeviceModel.cpp
        backend/CavaMonitor.h
        backend/CavaMonitor.cpp
        backend/SpectrumBars.h
        backend/SpectrumBars.cpp
)

target_include_directories(PillBackend PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/backend)

target_link_libraries(PillBackend PRIVATE Qt6::Core Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick)

set_target_properties(PillBackend PillBackendPlugin PROPERTIES
    BUILD_WITH_INSTALL_RPATH TRUE
    INSTALL_RPATH "$ORIGIN"
)

add_custom_command(TARGET PillBackendPlugin POST_BUILD
    COMMAND sed -i "/^prefer/d" ${CMAKE_CURRENT_BINARY_DIR}/qmldir
    COMMENT "Stripping prefer line from generated qmldir"
)

# Install plugin library and QML registration files
install(TARGETS PillBackend PillBackendPlugin
  LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}/qt6/qml/PillBackend
)
install(FILES
  ${CMAKE_CURRENT_BINARY_DIR}/qmldir
  ${CMAKE_CURRENT_BINARY_DIR}/PillBackend.qmltypes
  DESTINATION ${CMAKE_INSTALL_LIBDIR}/qt6/qml/PillBackend
)

# Unit tests: cmake -B build -DBUILD_TESTING=ON && ctest --test-dir build
option(BUILD_TESTING "Build the unit tests" OFF)
if(BUILD_TESTING)
    enable_testing()
    find_package(Qt6 REQUIRED COMPONENTS Test)
    add_executable(enterprise_trust_test tests/enterprise_trust_test.cpp backend/EnterpriseTrust.cpp)
    target_include_directories(enterprise_trust_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/backend)
    target_compile_definitions(enterprise_trust_test PRIVATE TEST_DATA_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/data")
    target_link_libraries(enterprise_trust_test PRIVATE Qt6::Core Qt6::Network Qt6::Test)
    add_test(NAME enterprise_trust_test COMMAND enterprise_trust_test)
endif()
