cmake_minimum_required(VERSION 3.22)

# Apple Silicon by default; scripts/package_release.sh passes "arm64;x86_64". Must be set before project().
set(CMAKE_OSX_ARCHITECTURES "arm64" CACHE STRING "")
set(CMAKE_OSX_DEPLOYMENT_TARGET "12.0" CACHE STRING "" FORCE)

project(EvilPetStudioVST3 VERSION 0.2.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

# JUCE location: pass -DJUCE_DIR=/path/to/JUCE to override.
set(JUCE_DIR "$ENV{HOME}/Developer/JUCE" CACHE PATH "Path to the JUCE framework")
if(NOT EXISTS "${JUCE_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "JUCE not found at ${JUCE_DIR}. Pass -DJUCE_DIR=<path>.")
endif()
add_subdirectory("${JUCE_DIR}" JUCE EXCLUDE_FROM_ALL)

# GUI-free sources shared by the plug-in and the tests.
set(CORE_SOURCES
    Source/Plugin/ParameterMapping.cpp
    Source/Plugin/LocalPanel.cpp
    Source/Plugin/DirectMidiOutput.cpp
    Source/Link/LinkDecoder.cpp
    Source/Link/LinkClient.cpp
    Source/Audio/CaptureBuffer.cpp
    Source/Audio/CoreAudioInput.cpp
    Source/Audio/AudioInputCapture.cpp)

file(GLOB GUI_SOURCES CONFIGURE_DEPENDS Source/Gui/*.cpp)

set(COMMON_DEFINITIONS
    JUCE_WEB_BROWSER=0
    JUCE_USE_CURL=0
    JUCE_VST3_CAN_REPLACE_VST2=0
    JUCE_REPORT_APP_USAGE=0)

# Release builds turn this off so packaging never overwrites the developer's installed plug-in.
option(EVILPET_INSTALL_PLUGIN "Copy the VST3 to ~/Library/Audio/Plug-Ins/VST3 after building" ON)

# Parameter ids and the bundle id are unchanged from 0.1.0 so existing Live sets keep their values.
juce_add_plugin(EvilPetStudio
    PRODUCT_NAME "Evil Pet Studio"
    COMPANY_NAME "Avocado Studio"
    BUNDLE_ID "studio.evilpet.vst3"
    PLUGIN_MANUFACTURER_CODE Avcd
    PLUGIN_CODE Evpt
    FORMATS VST3
    IS_SYNTH FALSE
    NEEDS_MIDI_INPUT FALSE
    NEEDS_MIDI_OUTPUT FALSE
    IS_MIDI_EFFECT FALSE
    EDITOR_WANTS_KEYBOARD_FOCUS FALSE
    VST3_CATEGORIES Fx Tools
    COPY_PLUGIN_AFTER_BUILD ${EVILPET_INSTALL_PLUGIN})

target_sources(EvilPetStudio PRIVATE
    ${CORE_SOURCES}
    ${GUI_SOURCES}
    Source/Plugin/PluginProcessor.cpp)
target_include_directories(EvilPetStudio PRIVATE Source)
target_compile_definitions(EvilPetStudio PUBLIC ${COMMON_DEFINITIONS})
target_link_libraries(EvilPetStudio
    PRIVATE juce::juce_audio_utils juce::juce_osc
    PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_lto_flags juce::juce_recommended_warning_flags)

# Offscreen render of the panel for visual checks against the app (tools/PanelSnapshot.cpp).
set(PANEL_SOURCES ${GUI_SOURCES})
list(FILTER PANEL_SOURCES EXCLUDE REGEX "PluginEditor\\.cpp$")
juce_add_console_app(PanelSnapshot PRODUCT_NAME "PanelSnapshot")
target_sources(PanelSnapshot PRIVATE ${PANEL_SOURCES} tools/PanelSnapshot.cpp)
target_include_directories(PanelSnapshot PRIVATE Source)
target_compile_definitions(PanelSnapshot PRIVATE ${COMMON_DEFINITIONS})
target_link_libraries(PanelSnapshot
    PRIVATE juce::juce_gui_basics
    PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_warning_flags)

# The real LinkClient against a running app (scripts/e2e_link.sh; virtual device only).
juce_add_console_app(LinkCheck PRODUCT_NAME "LinkCheck")
target_sources(LinkCheck PRIVATE Source/Link/LinkDecoder.cpp Source/Link/LinkClient.cpp tools/LinkCheck.cpp)
target_include_directories(LinkCheck PRIVATE Source)
target_compile_definitions(LinkCheck PRIVATE ${COMMON_DEFINITIONS} JUCE_MODAL_LOOPS_PERMITTED=1)
target_link_libraries(LinkCheck
    PRIVATE juce::juce_gui_basics juce::juce_osc
    PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_warning_flags)

# A real interface input through the capture path, read-only (no PET MIDI involved).
juce_add_console_app(CaptureCheck PRODUCT_NAME "CaptureCheck")
target_sources(CaptureCheck PRIVATE Source/Audio/CaptureBuffer.cpp Source/Audio/CoreAudioInput.cpp Source/Audio/AudioInputCapture.cpp
    tools/CaptureCheck.cpp)
target_include_directories(CaptureCheck PRIVATE Source)
target_compile_definitions(CaptureCheck PRIVATE ${COMMON_DEFINITIONS})
target_link_libraries(CaptureCheck
    PRIVATE juce::juce_audio_devices juce::juce_data_structures juce::juce_gui_basics
    PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_warning_flags)

# Unit tests: protocol decoding and parameter mapping, no GUI, no MIDI ports.
juce_add_console_app(EvilPetPluginTests PRODUCT_NAME "EvilPetPluginTests")
file(GLOB TEST_SOURCES CONFIGURE_DEPENDS tests/*.cpp)
target_sources(EvilPetPluginTests PRIVATE ${CORE_SOURCES} ${TEST_SOURCES})
target_include_directories(EvilPetPluginTests PRIVATE Source)
target_compile_definitions(EvilPetPluginTests PRIVATE ${COMMON_DEFINITIONS} JUCE_UNIT_TESTS=1)
target_link_libraries(EvilPetPluginTests
    PRIVATE juce::juce_audio_devices juce::juce_data_structures juce::juce_osc
    PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_warning_flags)
