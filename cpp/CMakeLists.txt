cmake_minimum_required(VERSION 3.10)

project ( mleff )

option(RELEASE     "build optimized release (-O3/-Ofast) rather than debug? (-g -Og)"      OFF)
option(WITH_ASAN   "use runtime memory sanitizer (asan) to trace segfaults and mem-leaks?" OFF)

if(RELEASE)
    set(CMAKE_BUILD_TYPE Release)
    add_definitions(-DRELEASEBUILD)
else()
    set(CMAKE_BUILD_TYPE Debug)
    add_definitions(-DDEBUGBUILD)
endif()
if( UNIX )
    SET( CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++20 -fPIC -fno-strict-aliasing" )
endif()
message ( "CMAKE_BUILD_TYPE "   ${CMAKE_BUILD_TYPE} )
if (  CMAKE_BUILD_TYPE MATCHES Debug )
    if ( WITH_ASAN )
        SET( AXULIARY_COMPILE_FLAGS "-g -Og -march=native -fsanitize=address -fno-omit-frame-pointer")
    else()
        SET( AXULIARY_COMPILE_FLAGS "-g -Og -march=native")
    endif()
else()
    SET( AXULIARY_COMPILE_FLAGS "-w -Ofast -march=native -mtune=native")
endif()

### flags always there
SET( IGNORE_WARRNING_FLAGS "-Wno-int-to-pointer-cast -Wno-switch -Wno-reorder -Wno-deprecated -Wno-maybe-uninitialized -Wno-char-subscripts -Wno-write-strings -Wno-format -Wno-parentheses -Wno-unused-but-set-variable  -Wno-narrowing -Wno-unused-result  -Wno-sign-compare -Wno-strict-aliasing -Wno-unused-variable -Wno-unused-value -Wno-comment -Wno-misleading-indentation " )
SET( WARRNING_TO_ERROR     "-Werror=return-type -Werror=init-self -Werror=uninitialized -Werror=implicit-fallthrough -Werror=tautological-compare -Werror=delete-non-virtual-dtor")
SET( CMAKE_CXX_FLAGS  "${CMAKE_CXX_FLAGS} ${AXULIARY_COMPILE_FLAGS} ${IGNORE_WARRNING_FLAGS} ${WARRNING_TO_ERROR}" )
message("BUILD FFLAGS : " )
message ( ${CMAKE_CXX_FLAGS} )

include_directories(
    ${CMAKE_SOURCE_DIR}/include
    ${CMAKE_SOURCE_DIR}/include/math
    ${CMAKE_SOURCE_DIR}/include/molecular
    ${CMAKE_SOURCE_DIR}/include/dataStructures
    ${CMAKE_SOURCE_DIR}/include/base
)

add_subdirectory( libs )
