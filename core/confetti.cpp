#include "confetti.h"
#include <math.h>
#include <string.h>

static double unit(double value) { return fmin(1, fmax(0, value)); }

int dc_flight(double width, double height, DCRect dock, const DCRect *windows,
    int windowCount, double *piles, int binCount, int origin, int index, double radius,
    double seconds, double wind, int paper, uint32_t seed, DCPoint *points,
    double *angles, double *flips, DCTiming *timing)
{
    if (!(width > 0 && height > 0 && radius > 0 && seconds >= 1 && seconds <= 10)
        || origin < 0 || origin > 5 || index < 0 || !points || !angles || !flips || !timing
        || windowCount < 0 || (windowCount && !windows) || !piles || binCount < 1) return 0;
    constexpr double pi = 3.141592653589793;
    auto range = [&seed](double low, double high) {
        seed = seed * 1664525u + 1013904223u;
        return low + (high-low) * (seed / 4294967296.0);
    };
    auto landing = [&](double endX, double from, double to, double startX) {
        double highest = -INFINITY;
        DCRect result{};
        for (int slot = 0; slot < windowCount; ++slot) {
            const auto &edge = windows[slot];
            double ratio = unit((from-edge.high)/fmax(.001,from-to));
            double contact = startX + (endX-startX)*ratio;
            if (contact < edge.left || contact > edge.right || edge.high <= highest) continue;
            highest = edge.high;
            if (from >= highest && to <= highest) result = edge;
            if (edge.low <= to) break;
        }
        return result;
    };
    auto catchDock = [&](double horizontal,double previous,double size,double &vertical) {
        if (dock.right <= dock.left || horizontal < dock.left || horizontal > dock.right
        || previous-size < dock.high) return false;
        int bin = int((horizontal-dock.left)/12);
        if (bin < 0 || bin >= binCount || vertical-size > dock.high+piles[bin]) return false;
        vertical = dock.high+size+piles[bin];
        piles[bin] = fmin(30,piles[bin]+fmin(5,size*.75));
        return true;
    };
    double delay, duration;
    int landed = 100, release = 91, docked = 100;
    bool rain = origin == 2, even = index % 2 == 0;
    double phase = range(0,6.28), frequency = range(6,19);
    double sway = fmin(width*.06,85)*range(.26,1);
    double reach = width*range(.06,.91), peak = height*range(.55,1.22), speed = range(.85,1.25);
    switch (origin)
    {
        case 3: delay = seconds*(index%3)*.14; break;
        case 4: delay = seconds*range(0,.69); break;
        case 5: delay = even ? 0 : fmin(.22,seconds*.12); break;
        default: delay = seconds*range(0,rain ? .39 : .06); break;
    }
    duration = origin == 5 ? (seconds-delay)*range(.83,1) :
        fmin(seconds-delay,seconds*(origin == 4 ? range(.19,.35) : rain ? range(.54,.92) : range(.63,.94)));
    double slope = .48+.18*speed, entry = origin == 4 ? range(0,width+height*slope) : 0;
    double angle = wind+(index/2)*2.39996323+(even ? 0 : 1.2);
    double ringRadius = fmin(width,height)*(even ? .433 : .29)*(1+.065*(speed-1));
    double horizontal = range(0,width), vertical = height+radius+1;
    if (rain && dock.high-dock.low > dock.right-dock.left && index%24 == 0)
        horizontal = range(dock.left,dock.right);
    double velocityY = .08*height, velocityX = 0, bounce = 0, delta = duration/90;
    bool catchWindow = (origin == 3 ? index/3 : index)%3 == 0;
    DCRect surface{};
    for (int step = 0; step < DC_POSITIONS; step++)
    {
        double time = step/90.0, previous = vertical;
        if (docked <= step) { points[step] = points[step-1]; continue; }
        if (surface.right > surface.left)
        {
            double age = (step-landed)*delta, damping = exp(-2.35*delta);
            horizontal += velocityX*(1-damping)/2.35;
            velocityX *= damping;
            double offset = fmax(0,fmax(surface.left-horizontal,horizontal-surface.right));
            double turn = fmin(1,offset/radius);
            if (offset > 0) velocityX += (horizontal > surface.right ? 1 : -1)*620*delta*turn;
            vertical = surface.high+radius*sqrt(1-turn*turn)+bounce*fmax(0,sin(age*19))*exp(-11*age);
            if (offset >= radius)
            {
                surface = {};
                release = step;
                velocityY = fmin(210,fabs(velocityX)*.7);
            }
            points[step] = DCPoint{horizontal,vertical};
            continue;
        }
        if (release < step)
        {
            double age = (step-release)*delta;
            velocityY += (height*1.4/duration-velocityY)*(1-exp(-5*delta));
            velocityX += (36*sin(phase+age*4.5)-velocityX)*(1-exp(-3*delta));
            vertical -= velocityY*delta;
            horizontal += velocityX*delta;
        }
        else if (rain)
        {
            double gust = sin(wind+5*time+2*vertical/height)+.45*sin(phase+frequency*time*.53);
            double flutter = sin(phase+frequency*time+.7*gust);
            double terminal = height*speed*(1.32+.28*flutter+.16*cos(phase+23*time));
            velocityY += (terminal-velocityY)*.18;
            if (step > 0) vertical -= velocityY/90;
            horizontal += (sway*frequency*.48*flutter+fmin(165,width*.13)*gust)/90;
            horizontal = width-fabs(width-fabs(horizontal));
        }
        else if (origin == 3)
        {
            int cluster = index%3;
            double spread = fmin(width*.31,height*.41)*(.34+reach/width)*(1-exp(-8*time));
            horizontal = width*(cluster == 0 ? .5 : cluster == 1 ? .24 : .76)+spread*cos(phase)+24*time*sin(phase+11*time);
            vertical = height*(cluster == 0 ? .62 : .50)+spread*sin(phase)-height*.89*time*time;
        }
        else if (origin == 4)
        {
            double drop = (height+2*radius)*(.88*time+.12*time*time);
            horizontal = entry-slope*drop;
            vertical = height+radius-drop;
        }
        else if (origin == 5)
        {
            double fall = fmax(0,(time-.19)/.81);
            double distance = ringRadius*(1-exp(-16*time))*(1+fall*(speed-.74));
            horizontal = width/2+distance*cos(angle)+fall*(sway*sin(phase+10*time)+width*.06*sin(wind+6*time));
            vertical = height*.53+distance*sin(angle)-height*fall*fall*(.8+speed*.35)+fall*sway*cos(phase+9*time);
        }
        else
        {
            double travel = reach*(1-exp(-6*time))+34*time*sin(phase+17*time);
            vertical = peak*(1-exp(-13*time)-1.08*pow(time,1.55));
            horizontal = origin == 1 ? width/2+(even ? travel : -travel)*.54 : even ? travel : width-travel;
        }
        if (step > 0 && vertical < previous && (origin != 4 || time > .1) && (origin != 5 || time > .21))
        {
            if (catchDock(horizontal,previous,radius,vertical)) docked = step;
            else if (catchWindow && landed == 100 && time < .78)
            {
                double last = points[step-1].x;
                auto edge = landing(horizontal,previous-radius,vertical-radius,last);
                if (edge.right > edge.left)
                {
                    double floor = edge.high+radius;
                    double contact = last+(horizontal-last)*unit((previous-floor)/(previous-vertical));
                    if (contact >= edge.left && contact <= edge.right)
                    {
                        velocityX = fmax(-340,fmin(340,(horizontal-last)/delta*.89));
                        horizontal = contact;
                        bounce = fmin(radius*1.25,(previous-vertical)/delta*.032);
                        vertical = floor;
                        landed = step;
                        surface = edge;
                    }
                }
            }
        }
        points[step] = DCPoint{horizontal,vertical};
    }
    phase = range(0,6.28);
    double turns = paper ? range(-16,16) : range(-1.3,1.3), rate = range(12,42);
    angle = paper ? phase : 0;
    for (int step = 0; step < DC_SPINS; step++)
    {
        double time = step/45.0;
        if ((step*2 >= landed && step*2 <= release) || step*2 >= docked)
        {
            double goal = paper ? (round((angle-pi/2)/pi)+.5)*pi : 0;
            angle += (goal-angle)*.48;
            flips[step] = 1;
        }
        else
        {
            angle += turns*(1+.6*sin(phase+13*time))/45;
            flips[step] = .12+.88*fabs(cos(phase+rate*time+sin(phase+8*time)));
        }
        angles[step] = origin == 4 ? 0 : angle;
    }
    *timing = {delay, duration, landed, release, docked};
    return 1;
}

int dc_sweep(DCPoint cursor, DCPoint next, DCPoint old, DCPoint current,
    double hoverWidth, DCPoint *points, double *rotation)
{
    if (!points || !rotation) return 0;
    double dx = next.x-cursor.x, dy = next.y-cursor.y;
    if (hoverWidth > 0) {
        double offsetX = old.x-cursor.x, offsetY = old.y-cursor.y;
        double vx = dx+old.x-current.x, vy = dy+old.y-current.y;
        double fraction = unit((offsetX*vx+offsetY*vy)/fmax(.001,vx*vx+vy*vy));
        if (hypot(offsetX-fraction*vx,offsetY-fraction*vy) > fmax(7,hoverWidth*.39)) return 0;
        points[0] = {old.x+(current.x-old.x)*fraction,old.y+(current.y-old.y)*fraction};
        *rotation = 0;
        return 1;
    }
    double square = dx*dx+dy*dy;
    if (square <= 4) return 0;
    double speed = sqrt(square);
    double ratio = unit(((current.x-cursor.x)*dx+(current.y-cursor.y)*dy)/square);
    double rx = current.x-cursor.x-ratio*dx, ry = current.y-cursor.y-ratio*dy;
    double distance = hypot(rx,ry);
    if (distance >= 95) return 0;
    double force = (1-distance/95)*fmin(165,48+speed*3);
    double push = force*(rx/fmax(1,distance)+.7*dx/speed);
    double lift = force*(.85+.45*ry/fmax(1,distance)+.3*dy/speed);
    for (int step = 0; step < DC_SWEEP; ++step) {
        double time = step/24.0;
        points[step] = {current.x+push*(1-exp(-4*time)),current.y+lift*(1-exp(-6*time))-240*time*time};
    }
    *rotation = push*.055;
    return DC_SWEEP;
}

int dc_events(int mode, int custom)
{
    switch (mode) {
        case 1: return 1;
        case 2: return 0x8f;
        case 3: return 0x1ff;
        case 4: return custom & 0x1ff;
        default: return 0;
    }
}

int dc_remaining(int cooldown, double elapsed)
{
    return int(ceil(fmax(0,cooldown-fmax(0,elapsed))));
}

int dc_valid_options(double count, double size, double seconds, int saved)
{
    return count >= (saved ? 10 : 1) && count <= 600 && count == floor(count)
        && size >= .5 && size <= 2.5 && seconds >= 1 && seconds <= 10;
}

int dc_option(const char *name)
{
    static const char *const flags[] = {"type","emoji","count","size","duration","origin","screen","color","on-hit","pairs"};
    if (name) for (int index = 0; index < 10; ++index)
        if (strcmp(flags[index],name) == 0) return index;
    return -1;
}
