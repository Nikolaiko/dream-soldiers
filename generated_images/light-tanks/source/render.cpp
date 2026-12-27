// Dream Soldiers. Сборка атласов лёгких танков из исходников PNG.
// Запуск из корня проекта через build.sh.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <png.h>
#include <stdexcept>
#include <string>
#include <vector>
#include <zlib.h>
using namespace std;
namespace fs = std::filesystem;
using byte_t = unsigned char;
struct Color {
    byte_t r, g, b, a;
};
struct Image {
    int w = 0, h = 0;
    vector<Color> p;
    Image(int width = 0, int height = 0) : w(width), h(height), p(w * h) {}
    Image(string name) {
        png_image d{};
        d.version = PNG_IMAGE_VERSION;
        if (!png_image_begin_read_from_file(&d, name.c_str()))
            throw runtime_error(name + ": " + d.message);
        d.format = PNG_FORMAT_RGBA;
        w = d.width;
        h = d.height;
        p.resize(w * h);
        if (!png_image_finish_read(&d, nullptr, p.data(), 0, nullptr))
            throw runtime_error(name + ": " + d.message);
        png_image_free(&d);
    }
    Color &at(int x, int y) { return p[y * w + x]; }
    void save(string name) {
        png_image d{};
        d.version = PNG_IMAGE_VERSION;
        d.width = w;
        d.height = h;
        d.format = PNG_FORMAT_RGBA;
        if (!png_image_write_to_file(&d, name.c_str(), false, p.data(), 0, nullptr))
            throw runtime_error(name);
    }
    Image sub(int x0, int y0, int width, int height) {
        if (x0 < 0 || y0 < 0 || x0 + width > w || y0 + height > h)
            throw runtime_error("Sprite outside the sheet");
        Image out(width, height);
        for (int y = 0; y < height; y++)
            copy_n(&at(x0, y + y0), width, &out.at(0, y));
        return out;
    }
    void add(Image &other, int x0, int y0, bool flip = false) {
        for (int y = 0; y < other.h; y++)
            for (int x = 0; x < other.w; x++) {
                auto pix = other.at(flip ? other.w - x - 1 : x, y);
                if (!pix.a)
                    continue;
                if (x0 + x < 0 || x0 + x >= w || y0 + y < 0 || y0 + y >= h)
                    continue;
                auto &v = at(x0 + x, y0 + y);
                if (!v.a || pix.a == 255) {
                    v = pix;
                    continue;
                }
                int a = pix.a * 255, b = (255 - pix.a) * v.a;
                auto mix = [&](int i, int j) { return byte_t((i * a + j * b) / (a + b)); };
                v = {mix(pix.r, v.r), mix(pix.g, v.g), mix(pix.b, v.b), byte_t((a + b + 127) / 255)};
            }
    }
    void red() {
        auto smooth = [](double a, double b, double v) {
            double t = clamp((v - a) / (b - a), 0., 1.);
            return t * t * (3 - 2 * t);
        };
        for (auto &c : p) {
            if (!c.a)
                continue;
            double hi = max({c.r, c.g, c.b}), lo = min({c.r, c.g, c.b}), d = hi - lo;
            if (d < 1 || d / hi < .12 || c.r > lo)
                continue;
            double h = hi == c.b ? 240 + 60 * (c.r - c.g) / d : 120 + 60 * (c.b - c.r) / d;
            if (h < 165 || h > 258)
                continue;
            double t = smooth(.12, .35, d / hi) * smooth(.05, .18, hi / 255.);
            double h2 = (-10 + (h - 222) * .32) / 60;
            c = {byte_t(round((1 - t) * c.r + t * hi)),
                 byte_t(round((1 - t) * c.g + t * (lo + max(0., h2) * d))),
                 byte_t(round((1 - t) * c.b + t * (lo + max(0., -h2) * d))), c.a};
        }
    }
};
struct Rect {
    int x = 99999, y = 99999, r = 0, b = 0, n = 0;
    void put(int i, int j) {
        n++;
        x = min(x, i);
        y = min(y, j);
        r = max(r, i + 1);
        b = max(b, j + 1);
    }
    int w() { return r - x; }
    int h() { return b - y; }
};
vector<Rect> parts(Image &s, int threshold = 28) {
    vector<Rect> boxes;
    vector<bool> seen(s.w * s.h);
    vector<int> q;
    for (int k = 0; k < s.w * s.h; k++) {
        if (s.p[k].a < threshold || seen[k])
            continue;
        Rect r;
        q = {k};
        seen[k] = true;
        for (size_t p = 0; p < q.size(); p++) {
            int u = q[p], x = u % s.w, y = u / s.w;
            r.put(x, y);
            for (int j = max(0, y - 1); j <= min(s.h - 1, y + 1); j++)
                for (int i = max(0, x - 1); i <= min(s.w - 1, x + 1); i++) {
                    int v = j * s.w + i;
                    if (seen[v] || s.p[v].a < threshold)
                        continue;
                    seen[v] = true;
                    q.push_back(v);
                }
        }
        if (r.n > 25)
            boxes.push_back(r);
    }
    sort(boxes.begin(), boxes.end(), [](auto a, auto b) { return a.n > b.n; });
    return boxes;
}
string root = "generated_images/light-tanks/";
string names[] = {"move_left", "move_right", "move_up", "move_down", "attack", "death", "hit"};

struct Cel {
    Image cell;
    Rect all;
    int w() { return cell.w; }
    int h() { return cell.h; }
    Cel(Image src) : cell(std::move(src)) {
        auto boxes = parts(cell);
        if (!boxes.size()) {
            throw runtime_error("missing cel");
        }

        for (Rect r : boxes) {
            if (r.n < 38)
                continue;
            all.put(r.x, r.y);
            all.put(r.r - 1, r.b - 1);
        }
        if (!all.n)
            throw runtime_error("Empty sprite");
        all.x = max(0, all.x - 4);
        all.y = max(0, all.y - 4);
        all.r = min(w(), all.r + 4);
        all.b = min(h(), all.b + 4);
    }
};
int seam(Image &im, bool vert, int mid, int radius, int a, int b) {
    double best = 1e9;
    int cut = mid;
    for (int pos = mid - radius; pos <= mid + radius; pos++) {
        double score = abs(mid - pos) * .25;
        for (int t = a; t < b; t++)
            for (int d = -3; d <= 3; d++) {
                auto c = vert ? im.at(pos + d, t) : im.at(t, pos + d);
                if (c.a > 18)
                    score += c.a / (double)(abs(d) + 1);
            }
        if (score < best) {
            best = score;
            cut = pos;
        }
    }
    if (best > 100)
        cerr << "seam " << mid << " -> " << cut << " score " << best << endl;
    return cut;
}
vector<Cel> split(Image &s) {
    int cut = seam(s, false, s.h / 2, s.h / 12, 0, s.w);
    vector<Cel> result;
    for (int a : {0, 1}) {
        int top = a ? cut : 0, bottom = a ? s.h : cut;
        int start = 0;
        for (int i = 1; i <= 4; i++) {
            int end = i == 4 ? s.w : seam(s, true, s.w * i / 4, s.w / 15, top, bottom);
            result.emplace_back(s.sub(start, top, end - start, bottom - top));
            start = end;
        }
    }
    return result;
}

const double PI = M_PI;
double wave(double phase) { return sin(phase * 2 * PI); }
struct V {
    double x, y;
    V operator+(V v) const { return {x + v.x, y + v.y}; }
    V operator-(V v) const { return {x - v.x, y - v.y}; }
    V operator*(double s) const { return {x * s, y * s}; }
};
struct Pose {
    double c = 1, s = 0;
    V t = {0, 0};
    Pose() {}
    Pose(double angle, V center, V offset = {0, 0}) {
        c = cos(angle);
        s = sin(angle);
        t = center + offset - turn(center);
    }
    V turn(V p) const { return {c * p.x - s * p.y, s * p.x + c * p.y}; }
    V apply(V p) const { return turn(p) + t; }
    V local(V p) const {
        return {(p.x - t.x) * c + (p.y - t.y) * s, (p.y - t.y) * c - (p.x - t.x) * s};
    }
    Pose operator*(const Pose &o) const {
        Pose res;
        res.c = c * o.c - s * o.s;
        res.s = c * o.s + s * o.c;
        res.t = apply(o.t);
        return res;
    }
};
// Рисуем детали в тройном разрешении. Уменьшаем только готовый кадр.
const int SS = 3;
int grid(double v) { return (int)floor(v * SS); }
double point(int i) { return (i + .5) / SS; }
int px(double n) { return clamp((int)round(n), 0, 255); }
void over(Color &v, Color p, double opacity = 1) {
    if (!p.a || opacity <= 0)
        return;
    double a = min(1., opacity) * p.a, b = v.a * (1 - a / 255);
    if (b < .001) {
        v = p;
        v.a = px(a);
        return;
    }
    auto mix = [&](int i, int j) { return byte_t(px((i * a + j * b) / (a + b))); };
    v = {mix(p.r, v.r), mix(p.g, v.g), mix(p.b, v.b), byte_t(px(a + b))};
}
Color light(Color v, double tone) {
    auto k = [=](double a) { return byte_t(px(tone < 0 ? a * (1 + tone) : a + (255 - a) * tone)); };
    return {k(v.r), k(v.g), k(v.b), v.a};
}
double mod(double v, double period) { return v - period * floor(v / period); }
struct Art {
    Image tex;
    double sx, sy, ox, oy;
    Art(Image &im, Rect r, V pos, double width, double height)
        : tex(im), sx(r.w() / width), sy(r.h() / height), ox(r.x - pos.x * sx), oy(r.y - pos.y * sy) {}
    Color get(double x, double y) {
        int i = floor(ox + x * sx), j = floor(oy + y * sy);
        if (i < 0 || i >= tex.w || j < 0 || j >= tex.h)
            return {};
        return tex.at(i, j);
    }
    Color get(V p) { return get(p.x, p.y); }
};
struct Scene {
    Image out{SS * 512, SS * 512};
    template <class Paint> void draw(int l, int t, int r, int b, Paint func) {
        for (int j = grid(max(0, t)); j < grid(min(512, b)); j++)
            for (int i = grid(max(0, l)); i < grid(min(512, r)); i++)
                func(out.at(i, j), V{point(i), point(j)});
    }
    void put(Image &sprite, V pos, double dw, double dh, double alpha = 1, bool flip = false) {
        if (dw <= 0 || dh <= 0 || alpha <= 0)
            return;
        double left = pos.x - dw * .5, top = pos.y - dh * .5;
        if (left < -2 || top < -2 || left + dw > 514 || top + dh > 514)
            cerr << "margin " << left << "," << top << ".." << left + dw << "," << top + dh << endl;
        draw(floor(left), floor(top), ceil(left + dw), ceil(top + dh), [&](Color &dst, V p) {
            int x = floor((p.x - left) * sprite.w / dw), y = floor((p.y - top) * sprite.h / dh);
            if (x >= 0 && y >= 0 && x < sprite.w && y < sprite.h)
                over(dst, sprite.at(flip ? sprite.w - x - 1 : x, y), alpha);
        });
    }
    void glow(V pos, double radius, Color col, double a) {
        draw(floor(pos.x - radius), floor(pos.y - radius), ceil(pos.x + radius), ceil(pos.y + radius),
             [&](Color &dst, V p) {
                 auto d = p - pos;
                 double s = 1 - (d.x * d.x + d.y * d.y) / (radius * radius);
                 if (s > 0)
                     over(dst, col, a * s * s);
             });
    }
    Image render() {
        Image frame(512, 512);
        for (int y = 0; y < 512; y++)
            for (int x = 0; x < 512; x++) {
                unsigned a = 0, r = 0, g = 0, b = 0;
                for (int j = 0; j < SS; j++)
                    for (int i = 0; i < SS; i++) {
                        auto p = out.at(x * SS + i, y * SS + j);
                        a += p.a;
                        r += p.a * p.r;
                        g += p.a * p.g;
                        b += p.a * p.b;
                    }
                if (a >= SS * SS)
                    frame.at(x, y) = {byte_t((r + a / 2) / a), byte_t((g + a / 2) / a),
                                      byte_t((b + a / 2) / a), byte_t((a + SS * SS / 2) / (SS * SS))};
            }
        return frame;
    }
};

struct Pair {
    V a, b;
};
template <class T> T mix(T a, T b, double f) { return a * (1. - f) + b * f; }
Color rgb(unsigned c) { return {(byte_t)(c >> 16), (byte_t)(c >> 8), (byte_t)c, 255}; }

// Координаты деталей сняты с оригиналов light_tank_01 и light_tank_02.
struct Model {
    bool low;
    V origin;
    double scale;
    V index(V p) { return (p - origin) * (1. / scale); }
    V coords(V p) { return origin + p * scale; }
    Model(bool b) : low(b) {
        scale = low ? 365. / 1473 : 356. / 1399;
        origin = low ? V{74, 175} - V{34, 101} * scale : V{78, 140} - V{68, 20} * scale;
    }
};
void poly(Scene &s, Color color, vector<V> vertices) {
    double u = 512, v = 0;
    for (auto p : vertices) {
        u = min(u, p.y);
        v = max(v, p.y);
    }
    for (int j = max(0, grid(u)); j <= min(512 * SS - 1, grid(v)); j++) {
        double y = point(j);
        int x[32], n = 0;
        auto prev = vertices.back();
        for (auto p : vertices) {
            if ((p.y > y) != (prev.y > y))
                x[n++] = int(ceil(SS * (p.x + (y - p.y) * (prev.x - p.x) / (prev.y - p.y)) - .5));
            prev = p;
        }
        sort(x, x + n);
        for (int i = 0; i + 1 < n; i += 2) {
            int a = max(0, x[i]), b = min(SS * 512, x[i + 1]);
            if (a < b)
                fill_n(&s.out.at(a, j), b - a, color);
        }
    }
}
// Каждая пара точек задаёт внутренний и внешний край звена в проекции.
struct Loop {
    vector<Pair> points;
    Loop(Model model, initializer_list<Pair> mesh) {
        for (auto p : mesh)
            points.push_back({model.coords(p.a), model.coords(p.b)});
    }
    V at(double phase, double v) const {
        int n = points.size();
        double q = mod(phase, n);
        int i = floor(q);
        auto a = points[i], b = points[(i + 1) % n];
        return mix(mix(a.a, a.b, v), mix(b.a, b.b, v), q - i);
    }
    void draw(Scene &scene, double shift, bool far) {
        const int count = points.size();
        for (int i = 0; i < count; i++)
            poly(scene, rgb(0x160f12),
                 {at(i, -.045), at(i + .5, -.045), at(i + 1, -.045), at(i + 1, 1.05), at(i + .5, 1.05),
                  at(i, 1.05)});
        for (int i = 0; i < count; i++) {
            double q = i + shift;
            auto p = [&](double u, double v) { return at(q + u, v); };
            V n = p(.5, 1) - p(.5, 0);
            double a = atan2(n.y, n.x);
            double lit = clamp(.45 - .42 * sin(a) + .11 * cos(a), 0., 1.);
            double shade = far ? -.50 : -.18;
            auto paint = [&](double val) { return light(rgb(0x81645a), shade + val); };
            auto pad = [&](double margin, Color col) {
                double l = .04 + margin, r = .96 - margin, t = .035 + margin, b = .965 - margin;
                poly(scene, col,
                     {p(l + .12, t), p(.5, t), p(r - .12, t), p(r, t + .12), p(r, .6), p(r, b - .12),
                      p(r - .12, b), p(.5, b), p(l + .12, b), p(l, b - .12), p(l, .4), p(l, t + .12)});
            };
            pad(0, rgb(0x100b0e));
            pad(.06, paint(-.20 + .14 * lit));
            poly(scene, paint(.05 + .22 * lit),
                 {p(.12, .22), p(.23, .105), p(.78, .105), p(.87, .19), p(.75, .245), p(.25, .22),
                  p(.17, .8), p(.115, .72)});
            poly(scene, paint(-.08 + .24 * lit),
                 {p(.2, .26), p(.27, .20), p(.73, .2), p(.81, .26), p(.81, .69), p(.76, .78),
                  p(.20, .78)});
            poly(scene, paint(-.27 + .16 * lit),
                 {p(.2, .78), p(.81, .74), p(.87, .81), p(.77, .91), p(.21, .91), p(.15, .83)});
            if (!far)
                poly(scene, paint(.25 + .32 * lit),
                     {p(.115, .26), p(.2, .11), p(.54, .11), p(.24, .17), p(.14, .37)});
        }
    }
};
Loop sideLoop(Model m) {
    if (!m.low)
        return {m, {{{173, 633}, {194, 567}}, {{243, 624}, {267, 571}}, {{317, 631}, {343, 575}},
                    {{393, 636}, {423, 579}}, {{474, 643}, {506, 584}}, {{554, 649}, {588, 595}},
                    {{635, 656}, {671, 602}}, {{720, 663}, {756, 620}}, {{775, 683}, {834, 646}},
                    {{821, 739}, {937, 701}}, {{840, 826}, {959, 816}}, {{812, 880}, {928, 886}},
                    {{770, 917}, {839, 949}}, {{717, 926}, {732, 978}}, {{634, 915}, {640, 967}},
                    {{546, 907}, {549, 963}}, {{459, 900}, {461, 954}}, {{374, 894}, {375, 947}},
                    {{292, 888}, {292, 941}}, {{210, 881}, {210, 931}}, {{164, 852}, {125, 900}},
                    {{133, 817}, {89, 840}},  {{122, 748}, {72, 750}},  {{134, 687}, {89, 655}}}};
    return {m, {{{115, 658}, {85, 613}},   {{231, 654}, {212, 570}},  {{377, 645}, {370, 569}},
                {{579, 650}, {577, 570}},  {{758, 652}, {774, 578}},  {{870, 685}, {957, 645}},
                {{931, 727}, {1057, 705}}, {{924, 794}, {1053, 782}}, {{898, 842}, {1031, 844}},
                {{851, 883}, {955, 894}},  {{824, 874}, {841, 910}},  {{748, 871}, {752, 910}},
                {{661, 870}, {661, 906}},  {{575, 867}, {575, 906}},  {{492, 865}, {492, 904}},
                {{411, 863}, {409, 904}},  {{327, 861}, {326, 898}},  {{242, 859}, {243, 896}},
                {{184, 847}, {167, 883}},  {{138, 807}, {105, 836}},  {{113, 759}, {56, 772}},
                {{102, 697}, {45, 694}}}};
}
Loop farLoop(Model m) {
    if (m.low)
        return {m,
                {{{872, 758}, {884, 833}},
                 {{1221, 596}, {1300, 617}},
                 {{1251, 664}, {1331, 675}},
                 {{1232, 731}, {1312, 732}},
                 {{1196, 779}, {1276, 791}},
                 {{1147, 806}, {1220, 835}},
                 {{1089, 810}, {1128, 854}},
                 {{1035, 817}, {1044, 864}},
                 {{941, 804}, {947, 876}}}};
    return {m,
            {{{835, 792}, {802, 852}},
             {{1231, 659}, {1354, 640}},
             {{1276, 686}, {1394, 679}},
             {{1283, 772}, {1376, 757}},
             {{1236, 827}, {1343, 836}},
             {{1172, 864}, {1264, 891}},
             {{1109, 877}, {1138, 929}},
             {{1028, 878}, {1047, 922}},
             {{952, 870}, {967, 917}}}};
}
double edge(const vector<V> &line, double x) {
    if (x <= line.front().x)
        return line.front().y;
    for (int k = 1; k < line.size(); k++) {
        if (x <= line[k].x) {
            V a = line[k - 1], b = line[k];
            return mix(a.y, b.y, (x - a.x) / (b.x - a.x));
        }
    }
    return line.back().y;
}
// Нижняя кромка подрессоренного корпуса отделяет его от ходовой части.
const vector<V> roundEdge = {{1, 625},    {115, 620},  {155, 594},  {209, 566},  {285, 570},
                             {468, 581},  {650, 605},  {730, 621},  {810, 645},  {849, 694},
                             {872, 721},  {962, 710},  {974, 871},  {1160, 838}, {1224, 810},
                             {1263, 759}, {1293, 694}, {1396, 670}, {1425, 680}};
const vector<V> lowEdge = {{0, 599},    {77, 623},   {175, 706},  {826, 727},
                           {921, 680},  {1035, 671}, {1050, 807}, {1151, 780},
                           {1204, 727}, {1264, 632}, {1330, 620}, {1490, 600}};
void wheel(Scene &s, Model m, Art &side, V center, double theta) {
    V c = m.coords(center);
    double rx = m.low ? 59. : 79., ry = m.low ? 69. : 95.;
    double co = cos(theta), si = sin(theta);
    s.draw(c.x - 25, c.y - 30, c.x + 26, c.y + 31, [&](Color &dst, V p) {
        V v = m.index(p) - center;
        double u = v.x / rx, w = v.y / ry, d = u * u + w * w;
        if (d > 1 || d < (m.low ? .145 : .19))
            return;
        V source = center + V{(u * co + w * si) * rx, (w * co - u * si) * ry};
        Color clr = side.get(source);
        if (m.low && source.y < edge(lowEdge, source.x) + 4)
            clr = side.get(center * 2. - source);
        dst = clr;
    });
}

struct FX {
    vector<Image> fx;
    FX() {
        Image s(root + "source/effects.png");
        for (auto b : vector<Rect>{{52, 110, 544, 484},
                                   {623, 194, 1001, 436},
                                   {1148, 169, 1450, 453},
                                   {110, 590, 477, 924},
                                   {525, 692, 971, 908},
                                   {1082, 772, 1435, 900}})
            fx.emplace_back(s.sub(b.x, b.y, b.w(), b.h()));
    }
    void dust(Scene &s, V pos, double phase, double size, bool flip = false) {
        double t = mod(phase, 1.);
        double k = sin(PI * t);
        double w = size * (.46 + .64 * t);
        double x = pos.x + (flip ? 1 : -1) * t * size * .48;
        s.put(fx[4], {x, pos.y - 12 * t}, w, w * .49, .84 * k, flip);
        s.put(fx[5], {x + (flip ? 1 : -1) * .24 * size, pos.y - 16 * t + 3}, .78 * w, .28 * w, k, flip);
    }
    void muzzle(Scene &s, V end, int c, bool low) {
        if (c == 3) {
            double w = min(low ? 100. : 119., 505 - end.x + 7);
            auto pos = end + V{w * .5 - 7, -3};
            s.glow(end + V{12, -4}, 51, {255, 176, 35, 255}, .51);
            s.put(fx[0], pos, w, w * (low ? .86 : 1.04));
            s.glow(end + V{8, 0}, 21, {255, 237, 131, 255}, .87);
        } else if (c == 4) {
            double w = min(79., 505 - end.x);
            s.put(fx[1], end + V{w * .45, -3}, w, w * .68);
        } else if (c == 5 || c == 6) {
            double w = c == 5 ? 54 : 63;
            s.put(fx[3], end + V{w * .46, c == 5 ? -23. : -44.}, w, w * .90, c == 5 ? .84 : .40);
        }
    }
    void impact(Scene &s, V spot, int c) {
        if (c == 1 || c == 2 || c == 3) {
            double w = c == 1 ? 57 : c == 2 ? 112 : 89;
            if (c == 3)
                spot = spot + V{19, -16};
            s.glow(spot, 63, {255, 148, 34, 255}, c == 3 ? .22 : .8);
            s.put(fx[2], spot + V{w * .34, -w * .46}, w, .92 * w, c == 3 ? .68 : 1.);
            s.put(fx[2], spot + V{-w * .22, -w * .28}, w * .51, w * .61, c == 3 ? .48 : .98, true);
            s.glow(spot, 23, {255, 249, 203, 255}, c == 3 ? .32 : .93);
        } else if (c == 4 || c == 5) {
            s.put(fx[3], spot + V{24., c == 4 ? -21. : -42.}, 57, 51, c == 4 ? .64 : .23);
        }
    }
};
struct Action {
    double phase = 0, tilt = 0, dx = 0, dy = 0, elev = 0, recoil = 0, whiten = 0;
    Action(bool low, int row, int i) {
        if (row == 1) {
            phase = i / 8.;
            tilt = (wave(phase) * .021 + wave(phase * 2 + .16) * .011) * (low ? .76 : 1.);
            dy = (wave(phase * 2 - .18) * 3.2 + wave(phase + .24)) * (low ? .76 : 1.);
            elev = wave(phase - .2) * (low ? .02 : .037);
        }
        if (row == 4) {
            double rock[] = {0, .012, .021, -.043, -.055, .019, .008, 0};
            double push[] = {0, 0, 1, -9, -11, 2, 1, 0};
            double spring[] = {0, 1, 4, 0, 4, 3, -1, 0};
            double aim[] = {0, -.026, -.074, -.105, -.121, -.047, .012, 0};
            double retract[] = {0, 0, 0, 34, 26, 10, 2, 0};
            dx = push[i] * (low ? .88 : 1);
            dy = spring[i];
            tilt = rock[i] * (low ? .68 : 1);
            elev = aim[i] * (low ? .71 : 1);
            recoil = retract[i] * (low ? 1.13 : 1);
        }
        if (row == 6) {
            double push[] = {0, -4, -12, -9, 4, 2, -1, 0};
            double angle[] = {0, .021, .06, .045, -.024, -.016, .005, 0};
            double drop[] = {0, 2, 6, 6, -3, 1, 0, 0};
            double gun[] = {0, -.03, -.11, -.14, .051, .035, -.028, 0};
            double pale[] = {0, .29, .47, .12, 0, 0, 0, 0};
            dx = push[i];
            tilt = angle[i];
            dy = drop[i];
            elev = gun[i];
            whiten = pale[i];
        }
    }
};
struct Tank : Model {
    FX effects;
    Image raw, views;
    Art side;
    Loop tread, far;
    string folder;
    vector<Cel> death;
    Tank(bool low)
        : Model(low),
          raw("generated_images/unit-concepts/source/light_tank_0" + string(low ? "2" : "1") + ".png"),
          side(raw, {0, 0, raw.w, raw.h}, {0, 0}, raw.w, raw.h), tread(sideLoop(*this)),
          far(farLoop(*this)) {
        folder = root + "source/" + string(low ? "low" : "round") + "/";
        views = Image(folder + "views.png");
        if (views.w != 1774 || views.h != 887)
            throw runtime_error("Unexpected views.png layout");
        Image s(folder + "death.png");
        death = split(s);
    }
    Image sideView(int row, int i) {
        Scene scene;
        Action motion(low, row, i);
        double phase = motion.phase;
        int edgeheight = low ? 380 : 387;
        V base = coords(low ? V{670, 764} : V{730, 782});
        V pin = coords(low ? V{985, 367} : V{1048, 317});
        V mouth = coords(low ? V{1493, 366} : V{1444, 309});
        Pose hull(motion.tilt, base, {motion.dx, motion.dy});
        Pose barrel = hull * Pose(motion.elev, pin) * Pose(0, pin, {-motion.recoil, 0});
        V antenna = coords({490, 245});
        Pose spring = hull * Pose(-motion.tilt * 2.7 + wave(phase * 2) * .046, antenna);
        const auto &rim = low ? lowEdge : roundEdge;
        const vector<V> hubs = low ? vector<V>{{248, 761}, {438, 769}, {632, 775}, {827, 775}}
                                   : vector<V>{{253, 756}, {485, 775}, {726, 795}};
        if (row == 1) {
            effects.dust(scene, {102, double(edgeheight - 32)}, phase + .05, 84);
            effects.dust(scene, {101, double(edgeheight - 18)}, phase + .55, 79);
        }
        if (low)
            poly(scene, rgb(0x1b1115),
                 {coords({820, 690}), coords({1248, 563}), coords({1313, 669}), coords({1135, 829}),
                  coords({856, 850})});
        else
            poly(scene, rgb(0x181216),
                 {coords({808, 704}), coords({1260, 560}), coords({1360, 692}), coords({1192, 879}),
                  coords({916, 890})});
        far.draw(scene, phase * 3, true);
        // Track wells and wheels stay on the ground while sprung armor moves above.
        scene.draw(76, 272, 424, 395, [&](Color &dst, V p) {
            V t = index(p);
            if (t.x < (low ? 1050 : 966) && t.y > edge(rim, t.x) - 63) {
                Color original = side.get(t);
                if (original.a > 0) {
                    if (t.y < edge(rim, t.x) + 3)
                        original = rgb(0x1d1418);
                    over(dst, original);
                }
            }
        });
        // За цикл лента проходит три звена. Колёса проходят два сектора из пяти
        // у круглой модели и половину оборота у низкой.
        for (auto center : hubs)
            wheel(scene, *this, side, center, phase * (low ? PI : PI * .8));
        tread.draw(scene, phase * 3, false);
        // Recess behind the mantlet. The tube retracts before the hull reaches full pitch.
        const double stop = low ? 1028 : 1069;
        scene.draw(48, 110, 462, 395, [&](Color &dst, V p) {
            auto t = index(hull.local(p));
            if ((!low && t.x < 535 && t.y < 253) || t.y > edge(rim, t.x))
                return;
            if (t.x > stop && t.y < (low ? 421 : 407))
                return;
            auto c = side.get(t);
            if (c.a && motion.whiten > 0)
                c = light(c, motion.whiten);
            over(dst, c);
        });
        if (!low)
            scene.draw(120, 98, 240, 226, [&](Color &dst, V p) {
                auto t = index(spring.local(p));
                if (t.x < 535 && t.y < 256)
                    over(dst, light(side.get(t), motion.whiten));
            });
        scene.draw(264, 117, 470, 290, [&](Color &dst, V p) {
            V t = index(barrel.local(p)), local = index(hull.local(p));
            if (local.x < stop - 7 || t.x < stop - 15 || t.y > (low ? 421 : 407))
                return;
            over(dst, light(side.get(t), motion.whiten));
        });
        if (row == 1) {
            effects.dust(scene, {121, double(edgeheight - 11)}, phase + .32, 87);
        }
        if (row == 4) {
            effects.muzzle(scene, barrel.apply(mouth), i, low);
            if (i == 3 || i == 4) {
                effects.dust(scene, {97., double(edgeheight - 21)}, .40 + (i - 3) * .35, 76);
                scene.glow(hull.apply(coords(low ? V{1110, 574} : V{1255, 516})), 65,
                           {255, 161, 39, 255}, i == 3 ? .34 : .12);
            }
        }
        if (row == 6)
            effects.impact(scene, hull.apply(coords(low ? V{1126, 567} : V{1138, 636})), i);
        return scene.render();
    }
    Image vertical(bool front, int i);
    Image explode(int i);
};
Image Tank::vertical(bool front, int i) {
    Scene s;
    double t = i / 8., cx = low ? (front ? 444 : 1332) : (front ? 470 : 1301);
    double pitch = low ? 46.8 : 52.4, baseY = low ? 750 : 778, ground = low ? 377 : 385;
    double width = low ? 238 : 246, k = width / 605.;
    double sway = wave(t) * (low ? .023 : .033), spring = wave(t * 2 + .18) * (low ? 3.5 : 4.7);
    V anchor = {256., ground};
    Pose suspension(sway, anchor + V{0, -58}, {wave(t + .5) * 1.5, spring});
    auto map = [&](V p) { return (p - anchor) * (1. / k) + V{cx, baseY}; };
    auto sample = [&](double x, double y) {
        int ix = floor(x), iy = floor(y);
        if (ix < 0 || ix >= views.w || iy < 0 || iy >= views.h)
            return Color{};
        return views.at(ix, iy);
    };
    // Move the visible run down toward the ground at the front and up at the rear.
    for (int sign : {-1, 1}) {
        double mid = sign < 0 ? (low ? -230. : -230.) : (low ? 230. : 229.);
        V center = anchor + V{mid * k, 0};
        double p = mod(t + (sign < 0 ? .58 : .1), 1.);
        effects.dust(s, center + V{sign * 10., front ? -16. : -5.}, p, 70, sign > 0);
        s.draw(center.x - 45, 258, center.x + 45, ground + 3, [&](Color &dst, V point) {
            auto v = map(point);
            double dx = abs(v.x - cx - mid), y = v.y;
            if (dx > 84 || y < 509 || y >= baseY)
                return;
            double halfWidth = low ? 46. : 51., a = clamp((y - (baseY - 52)) / 52., 0., 1.);
            if (dx > halfWidth + 11 - 8 * a * a)
                return;
            double run = mod((y - (low ? 617 : 618)) / pitch + (front ? -3. : 3.) * t, 1.);
            Color link = sample(v.x, (low ? 617. : 618.) + pitch * run);
            if (link.a < 235)
                link = rgb(0x211819);
            if (y >= baseY - 9 || dx > halfWidth + 6 - 9 * a * a)
                link = rgb(0x130d0e);
            over(dst, light(link, -.33 * a - .26 * clamp((586. - y) / 38., 0., 1.)));
        });
    }
    // Solid differential housing between the two track belts.
    poly(s, rgb(0x1a1216),
         {{256 - 175 * k, ground - 175 * k},
          {256 + 175 * k, ground - 175 * k},
          {256 + 176 * k, ground - 76 * k},
          {256 - 176 * k, ground - 76 * k}});
    s.draw(106, 70, 407, 393, [&](Color &dst, V pos) {
        V q = map(suspension.local(pos));
        double fromCenter = abs(q.x - cx);
        double sep = low ? 562. : 558.;
        if (fromCenter >= (low ? 166 : 167)) {
            sep += (low ? 12 : 9) * pow(min(1., abs(fromCenter - 230) / 62), 2);
            if (q.y >= sep + 5)
                return;
        } else if (q.y > baseY - 51 && fromCenter > 125)
            return;
        Color c = sample(q.x, q.y);
        over(dst, c);
    });
    if (!front) {
        effects.dust(s, anchor + V{-88, 1}, t + .36, 61);
        effects.dust(s, anchor + V{90, 0}, t + .91, 53, true);
    }
    if (front) {
        double strength = .20 + .09 * wave(t + .45);
        if (!low)
            for (double d : {-145., 146.})
                s.glow(suspension.apply(anchor + V{d, 487 - baseY} * k), 21, {255, 182, 52, 255},
                       strength);
        else
            s.glow(suspension.apply(anchor + V{0, (565 - baseY) * k}), 40, {255, 189, 63, 255},
                   strength * .62);
    }
    return s.render();
}
Image Tank::explode(int i) {
    if (!i)
        return sideView(4, 0);
    auto &c = death[i];
    Rect box = c.all;
    double factor = low ? 1.063 : .946;
    if (i == 7)
        factor *= .78;
    double ground = low ? 378 : 386;
    double y = i < 5 ? ground + 3 : i == 5 ? ground - 14 : i == 6 ? ground - 44 : ground - 85;
    auto cel = c.cell.sub(box.x, box.y, box.w(), box.h());
    Scene s;
    double alpha = i == 7 ? .77 : 1.;
    double center = (i <= 3 ? 255. : 247.) + ((i == 1 && !low) ? -6 : 0);
    s.put(cel, {center, y - cel.h * factor * .5}, cel.w * factor, cel.h * factor, alpha);
    return s.render();
}
Image compose(bool low) {
    Tank model(low);
    Image atlas(4096, 3584);
    for (int r = 1; r < 7; r++)
        for (int i = 0; i < 8; i++) {
            Image cel;
            if (r == 2 || r == 3)
                cel = model.vertical(r == 3, i);
            else if (r == 5)
                cel = model.explode(i);
            else
                cel = model.sideView(r, i);
            atlas.add(cel, 512 * i, 512 * r);
            if (r == 1)
                atlas.add(cel, 512 * i, 0, true);
        }
    return atlas;
}

using Bytes = vector<byte_t>;
void pushInt(Bytes &b, unsigned v) {
    for (int i = 24; i >= 0; i -= 8)
        b.push_back((v >> i) & 255);
}
void pushShort(Bytes &b, unsigned v) {
    b.push_back(v >> 8);
    b.push_back(v & 255);
}
void chunk(ofstream &out, const string &type, const Bytes &bytes) {
    Bytes block;
    pushInt(block, bytes.size());
    block.insert(block.end(), type.begin(), type.end());
    block.insert(block.end(), bytes.begin(), bytes.end());
    pushInt(block, crc32(0, block.data() + 4, block.size() - 4));
    out.write((char *)block.data(), block.size());
}
void writeClip(Image &atlas, int row, string path, vector<int> delays) {
    ofstream out(path, ios::binary);
    out.exceptions(ios::failbit | ios::badbit);
    out.write("\211PNG\r\n\032\n", 8);
    Bytes hdr;
    pushInt(hdr, 512);
    pushInt(hdr, 512);
    hdr.insert(hdr.end(), {8, 6, 0, 0, 0});
    chunk(out, "IHDR", hdr);
    Bytes control;
    pushInt(control, delays.size());
    pushInt(control, 0);
    chunk(out, "acTL", control);
    unsigned seq = 0;
    for (int k = 0; k < delays.size(); k++) {
        Image im = k == 8 ? Image(512, 512) : atlas.sub(512 * k, row * 512, 512, 512);
        Bytes desc;
        pushInt(desc, seq++);
        pushInt(desc, 512);
        pushInt(desc, 512);
        pushInt(desc, 0);
        pushInt(desc, 0);
        pushShort(desc, delays[k]);
        pushShort(desc, 1000);
        desc.insert(desc.end(), {0, 0});
        chunk(out, "fcTL", desc);
        Bytes raw(512 * 2049, 0);
        for (int y = 0; y < 512; y++)
            memcpy(&raw[y * 2049 + 1], &im.at(0, y), 2048);
        unsigned long n = compressBound(raw.size());
        Bytes payload;
        if (k)
            pushInt(payload, seq++);
        auto skip = payload.size();
        payload.resize(n + skip);
        if (compress2(payload.data() + skip, &n, raw.data(), raw.size(), 6) != Z_OK)
            throw runtime_error("deflate");
        payload.resize(n + skip);
        chunk(out, k ? "fdAT" : "IDAT", payload);
    }
    chunk(out, "IEND", {});
}
int main(int argc, char **argv) try {
    if (argc != 2)
        throw runtime_error("Specify a new output directory");
    fs::path destination(argv[1]);
    vector<int> delays[7];
    for (auto &v : delays)
        for (int j = 0; j < 8; j++) {
            int t;
            if (!(cin >> t) || t <= 0 || t > 60000)
                throw runtime_error("Invalid duration");
            v.push_back(t);
        }
    delays[4][7] += 650;
    delays[5].push_back(600);
    delays[6][7] += 800;
    if (!fs::create_directories(destination))
        throw runtime_error("Output directory already exists");
    for (bool low : {false, true}) {
        auto atlas = compose(low);
        string id = low ? "low" : "round";
        for (auto team : {"blue", "red"}) {
            if (string(team) == "red")
                atlas.red();

            auto dir = (destination / id / team).string() + "/";
            fs::create_directories(dir + "clips");
            atlas.save(dir + "atlas.png");
            fs::copy_file("generated_images/infantry-goggles/animations.json", dir + "animations.json");
            for (int r = 0; r < 7; r++)
                writeClip(atlas, r, dir + "clips/" + names[r] + ".png", delays[r]);
            cout << dir << endl;
        }
    }
} catch (const exception &e) {
    cerr << e.what() << endl;
    return 1;
}
