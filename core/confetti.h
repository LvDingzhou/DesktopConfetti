#pragma once
#include <stdint.h>

#if defined(_WIN32) && defined(DC_BUILD)
#define DC_API __declspec(dllexport)
#else
#define DC_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

enum { DC_POSITIONS = 91, DC_SPINS = 46, DC_SWEEP = 25 };
typedef struct { double x, y; } DCPoint;
typedef struct { double left, low, right, high; } DCRect;
typedef struct {
    double delay, duration;
    int landed, release, docked;
} DCTiming;

DC_API int dc_flight(double width, double height, DCRect dock, const DCRect *windows,
    int windowCount, double *piles, int binCount, int origin, int index, double radius,
    double seconds, double wind, int paper, uint32_t seed, DCPoint *points,
    double *angles, double *flips, DCTiming *timing);
DC_API int dc_sweep(DCPoint cursor, DCPoint next, DCPoint old, DCPoint current,
    double hoverWidth, DCPoint *points, double *rotation);
DC_API int dc_events(int mode, int custom);
DC_API int dc_remaining(int cooldown, double elapsed);
DC_API int dc_valid_options(double count, double size, double seconds, int saved);
DC_API int dc_option(const char *name);
#ifdef __cplusplus
}
#endif
