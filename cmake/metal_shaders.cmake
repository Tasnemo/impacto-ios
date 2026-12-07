# Build the Vulkan shader sources through SPIR-V and into iOS Metal libraries.
# This file is included only when IMPACTO_RENDERER_METAL is enabled.

if(NOT VCPKG_HOST_TRIPLET)
    set(VCPKG_HOST_TRIPLET arm64-osx)
endif()
set(IMPACTO_VCPKG_HOST_TOOL_ROOTS
    "${VCPKG_INSTALLED_DIR}/${VCPKG_HOST_TRIPLET}/tools"
    "$ENV{VCPKG_ROOT}/installed/${VCPKG_HOST_TRIPLET}/tools"
    "$ENV{VCPKG_ROOT}/packages/glslang_${VCPKG_HOST_TRIPLET}/tools"
    "$ENV{VCPKG_ROOT}/packages/glslang_${VCPKG_HOST_TRIPLET}/tools/glslang"
    "$ENV{VCPKG_ROOT}/packages/spirv-cross_${VCPKG_HOST_TRIPLET}/tools"
    "$ENV{VCPKG_ROOT}/packages/spirv-cross_${VCPKG_HOST_TRIPLET}/tools/spirv-cross")
find_program(IMPACTO_GLSLANG_VALIDATOR glslangValidator
    HINTS ${IMPACTO_VCPKG_HOST_TOOL_ROOTS}
    REQUIRED)
find_program(IMPACTO_SPIRV_CROSS spirv-cross
    HINTS ${IMPACTO_VCPKG_HOST_TOOL_ROOTS}
    REQUIRED)
find_program(IMPACTO_XCRUN xcrun REQUIRED)
if(CMAKE_OSX_SYSROOT MATCHES "iphonesimulator")
    set(IMPACTO_METAL_SDK iphonesimulator)
else()
    set(IMPACTO_METAL_SDK iphoneos)
endif()

file(GLOB IMPACTO_METAL_GLSL CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/src/shaders/vulkan/*.glsl")
list(SORT IMPACTO_METAL_GLSL)
list(LENGTH IMPACTO_METAL_GLSL IMPACTO_METAL_SHADER_COUNT)
if(IMPACTO_METAL_SHADER_COUNT EQUAL 0)
    message(FATAL_ERROR "No Vulkan GLSL shaders found for the Metal pipeline")
endif()

set(IMPACTO_METAL_SHADER_ROOT "${CMAKE_CURRENT_BINARY_DIR}/metal-shaders")
set(IMPACTO_METAL_SPV_DIR "${IMPACTO_METAL_SHADER_ROOT}/spv")
set(IMPACTO_METAL_MSL_DIR "${IMPACTO_METAL_SHADER_ROOT}/msl")
file(MAKE_DIRECTORY "${IMPACTO_METAL_SPV_DIR}" "${IMPACTO_METAL_MSL_DIR}")

# Keep the binding table in source order and use the original shader stem as
# the function name. This is consumed by the M3/M4 renderer code.
set(IMPACTO_METAL_BINDING_HEADER
    "${IMPACTO_METAL_SHADER_ROOT}/impacto_metal_shader_bindings.h")
file(WRITE "${IMPACTO_METAL_BINDING_HEADER}"
    "#pragma once\n#include <array>\n#include <string_view>\n\n"
    "namespace Impacto::Metal {\n"
    "struct ShaderBinding { std::string_view name; int binding; std::string_view kind; };\n"
    "struct ShaderBindings { std::string_view stage; std::array<ShaderBinding, 16> resources; int count; };\n\n")

set(IMPACTO_METAL_SPV_FILES)
set(IMPACTO_METAL_MSL_FILES)
set(IMPACTO_METAL_BINDING_TABLES)
foreach(IMPACTO_SHADER IN LISTS IMPACTO_METAL_GLSL)
    get_filename_component(IMPACTO_STEM "${IMPACTO_SHADER}" NAME_WE)
    if(IMPACTO_STEM MATCHES "_vert$")
        set(IMPACTO_STAGE vert)
    elseif(IMPACTO_STEM MATCHES "_frag$")
        set(IMPACTO_STAGE frag)
    else()
        message(FATAL_ERROR "Cannot infer shader stage from ${IMPACTO_SHADER}")
    endif()
    string(REGEX REPLACE "_(vert|frag)$" "" IMPACTO_SHADER_NAME "${IMPACTO_STEM}")
    set(IMPACTO_SPV "${IMPACTO_METAL_SPV_DIR}/${IMPACTO_STEM}.spv")
    set(IMPACTO_MSL "${IMPACTO_METAL_MSL_DIR}/${IMPACTO_STEM}.metal")
    add_custom_command(
        OUTPUT "${IMPACTO_SPV}"
        COMMAND "${IMPACTO_GLSLANG_VALIDATOR}" -V --target-env vulkan1.2
                -S "${IMPACTO_STAGE}" "${IMPACTO_SHADER}" -o "${IMPACTO_SPV}"
        DEPENDS "${IMPACTO_SHADER}"
        COMMENT "Compiling ${IMPACTO_STEM} to SPIR-V"
        VERBATIM)
    add_custom_command(
        OUTPUT "${IMPACTO_MSL}"
        COMMAND "${IMPACTO_SPIRV_CROSS}" "${IMPACTO_SPV}" --msl
                --msl-version 20400 --msl-ios
                --rename-entry-point main "${IMPACTO_STEM}" "${IMPACTO_STAGE}"
                --output "${IMPACTO_MSL}"
        DEPENDS "${IMPACTO_SPV}"
        COMMENT "Converting ${IMPACTO_STEM} to iOS MSL"
        VERBATIM)
    list(APPEND IMPACTO_METAL_SPV_FILES "${IMPACTO_SPV}")
    list(APPEND IMPACTO_METAL_MSL_FILES "${IMPACTO_MSL}")

    file(READ "${IMPACTO_SHADER}" IMPACTO_SHADER_TEXT)
    string(REGEX MATCHALL "layout\\(binding[ \t]*=[ \t]*[0-9]+\\)[^\\n]*"
        IMPACTO_RESOURCE_LINES "${IMPACTO_SHADER_TEXT}")
    set(IMPACTO_RESOURCE_INITIALIZERS)
    set(IMPACTO_RESOURCE_COUNT 0)
    foreach(IMPACTO_RESOURCE_LINE IN LISTS IMPACTO_RESOURCE_LINES)
        string(REGEX MATCH "binding[ \t]*=[ \t]*([0-9]+)" _ "${IMPACTO_RESOURCE_LINE}")
        set(IMPACTO_BINDING "${CMAKE_MATCH_1}")
        string(REGEX MATCH "uniform[ \t]+(sampler[0-9A-Za-z]*|[A-Za-z_][A-Za-z0-9_]*)[ \t]+([A-Za-z_][A-Za-z0-9_]*)"
            _ "${IMPACTO_RESOURCE_LINE}")
        set(IMPACTO_KIND "uniform")
        if(CMAKE_MATCH_1 MATCHES "^sampler")
            set(IMPACTO_KIND "sampler")
        endif()
        set(IMPACTO_RESOURCE_NAME "${CMAKE_MATCH_2}")
        if(NOT IMPACTO_RESOURCE_NAME)
            set(IMPACTO_RESOURCE_NAME "${CMAKE_MATCH_1}")
        endif()
        if(IMPACTO_RESOURCE_NAME)
            string(APPEND IMPACTO_RESOURCE_INITIALIZERS
                "    {\"${IMPACTO_RESOURCE_NAME}\", ${IMPACTO_BINDING}, \"${IMPACTO_KIND}\"},\n")
            math(EXPR IMPACTO_RESOURCE_COUNT "${IMPACTO_RESOURCE_COUNT} + 1")
        endif()
    endforeach()
    string(REGEX REPLACE "[^A-Za-z0-9_]" "_" IMPACTO_TABLE_NAME "${IMPACTO_STEM}")
    string(APPEND IMPACTO_METAL_BINDING_TABLES
        "inline constexpr ShaderBindings ${IMPACTO_TABLE_NAME}{\"${IMPACTO_SHADER_NAME}\", {\n"
        "${IMPACTO_RESOURCE_INITIALIZERS}    {},\n"
        "}, ${IMPACTO_RESOURCE_COUNT}"
        "};\n")
endforeach()
file(APPEND "${IMPACTO_METAL_BINDING_HEADER}" "${IMPACTO_METAL_BINDING_TABLES}"
    "inline constexpr int kMetalShaderCount = ${IMPACTO_METAL_SHADER_COUNT};\n}\n")

set(IMPACTO_METAL_AIR_FILES)
foreach(IMPACTO_MSL IN LISTS IMPACTO_METAL_MSL_FILES)
    get_filename_component(IMPACTO_MSL_STEM "${IMPACTO_MSL}" NAME_WE)
    set(IMPACTO_AIR "${IMPACTO_METAL_SHADER_ROOT}/air/${IMPACTO_MSL_STEM}.air")
    add_custom_command(
        OUTPUT "${IMPACTO_AIR}"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${IMPACTO_METAL_SHADER_ROOT}/air"
        COMMAND "${IMPACTO_XCRUN}" -sdk "${IMPACTO_METAL_SDK}" metal
                -c "${IMPACTO_MSL}" -o "${IMPACTO_AIR}"
        DEPENDS "${IMPACTO_MSL}"
        COMMENT "Compiling ${IMPACTO_MSL_STEM} with Metal"
        VERBATIM)
    list(APPEND IMPACTO_METAL_AIR_FILES "${IMPACTO_AIR}")
endforeach()

set(IMPACTO_METALLIB "${IMPACTO_METAL_SHADER_ROOT}/impacto.metallib")
add_custom_command(
    OUTPUT "${IMPACTO_METALLIB}"
    COMMAND "${IMPACTO_XCRUN}" -sdk "${IMPACTO_METAL_SDK}" metallib
            ${IMPACTO_METAL_AIR_FILES} -o "${IMPACTO_METALLIB}"
    DEPENDS ${IMPACTO_METAL_AIR_FILES}
    COMMENT "Linking impacto.metallib"
    VERBATIM)
add_custom_target(impacto_metal_shaders ALL DEPENDS "${IMPACTO_METALLIB}")
set(IMPACTO_METAL_SHADER_COUNT "${IMPACTO_METAL_SHADER_COUNT}" CACHE INTERNAL "Metal shader count")
set(IMPACTO_METALLIB "${IMPACTO_METALLIB}" CACHE INTERNAL "Metal library path")
set(IMPACTO_METAL_BINDING_HEADER "${IMPACTO_METAL_BINDING_HEADER}" CACHE INTERNAL "Metal binding header")
