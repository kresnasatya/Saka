#include "PlatformBootstrap.h"

__attribute__((constructor)) static void install_platform_when_tests_load(void) {
    saka_tests_install_platform();
}
