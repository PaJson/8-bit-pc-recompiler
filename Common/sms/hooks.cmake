# hooks.cmake - our hook code in a game's build (Games/sms/<slug>/CMakeLists.txt):
#
#   include("${CMAKE_CURRENT_SOURCE_DIR}/../../../Common/sms/hooks.cmake")
#   sms_add_hooks(<target> <Family>)
#
# compiles every .c file of Common/sms/<Family>/ and Common/sms/Shared/ into the game. The release kit makes
# libhooks_<Family>.a from the same files (Tools/release_kit/CMakeLists.txt), and Tools/make_release.py reads the
# family from this call. A new file in either folder is picked up at the next build (CONFIGURE_DEPENDS).
function(sms_add_hooks target family)
    set(_dir "${CMAKE_CURRENT_FUNCTION_LIST_DIR}")
    file(GLOB _src CONFIGURE_DEPENDS "${_dir}/${family}/*.c")
    if(NOT _src)
        message(FATAL_ERROR "sms_add_hooks: no hook code in ${_dir}/${family}")
    endif()
    file(GLOB _shared CONFIGURE_DEPENDS "${_dir}/Shared/*.c")
    target_sources(${target} PRIVATE ${_src} ${_shared})
endfunction()
