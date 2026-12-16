#include "confetti.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void check(bool valid, int line)
{
    if (!valid) {
        fprintf(stderr, "Failed at line %d\n", line);
        exit(1);
    }
}

#define REQUIRE(condition) check((condition), __LINE__)

int main()
{
    REQUIRE(dc_events(0,511) == 0 && dc_events(1,0) == 1);
    REQUIRE(dc_events(2,0) == 143 && dc_events(3,0) == 511 && dc_events(4,42) == 42);
    REQUIRE(dc_remaining(300,299.9) == 1 && dc_remaining(300,300) == 0);
    REQUIRE(dc_valid_options(1,.5,1,0) && !dc_valid_options(1,.5,1,1));
    REQUIRE(!dc_valid_options(600.5,1,1,0) && !dc_valid_options(60,NAN,1,1));
    REQUIRE(dc_option("on-hit") >= 0 && dc_option("unknown") < 0);
    DCPoint points[DC_POSITIONS]{};
    double angles[DC_SPINS]{}, flips[DC_SPINS]{}, piles[135]{}, rotation = 0;
    DCTiming timing{};
    const DCRect dock{0,0,1600,40}, windows[] = {{100,80,700,400},{200,90,600,240}};
    int landed = 0, released = 0, docked = 0;
    for (int origin = 0; origin < 6; ++origin) {
        for (int index = 0; index < 600; ++index) {
            REQUIRE(dc_flight(1600,900,dock,windows,2,piles,135,origin,index,5,5,1.2,1,
                71237u*index+origin,points,angles,flips,&timing));
            REQUIRE(timing.duration > 0 && timing.delay+timing.duration <= 5.00001);
            for (auto point : points) REQUIRE(fabs(point.x)<10000 && fabs(point.y)<10000);
            for (auto flip : flips) REQUIRE(flip >= .12 && flip <= 1);
            if (origin == 3) REQUIRE(fabs(timing.delay-.7*(index%3)) < .0001);
            if (origin == 5) REQUIRE(points[0].x == 800 && points[0].y == 477);
            if (timing.landed < DC_POSITIONS) {
                ++landed;
                REQUIRE(points[timing.landed].y == 405);
            }
            if (timing.release < DC_POSITIONS) ++released;
            if (timing.docked < DC_POSITIONS) {
                ++docked;
                REQUIRE(points[90].y == points[timing.docked].y && points[90].y <= 75);
            }
        }
    }
    REQUIRE(landed && released && docked);
    REQUIRE(dc_sweep({0,0},{0,0},{-20,0},{20,0},24,points,&rotation) == 1);
    REQUIRE(points[0].x == 0 && points[0].y == 0);
    REQUIRE(dc_sweep({0,0},{0,0},{0,0},{0,0},0,points,&rotation) == 0);
    REQUIRE(dc_sweep({0,0},{100,0},{0,0},{50,1},0,points,&rotation) == DC_SWEEP);
    REQUIRE(points[24].x > 50 && points[24].y < 1);
    puts("Shared core: 3600 flights, contacts, hover, policy and options passed");
}
