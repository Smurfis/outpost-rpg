#pragma once
#include <array>
#include <cstdint>
#include <vector>
namespace outpost {
using Quad=std::array<int,7>;
using Padded=std::array<std::uint8_t,5832>;
struct Result { int exposed=0; std::vector<Quad> quads; };
inline Result greedy(const Padded& voxels) {
    Result out;
    std::array<int,256> mask{};
    constexpr int offsets[]={1,-1,324,-324,18,-18};
    for(int face=0;face<6;++face) {
        const int ps=face<2?1:face<4?324:18;
        const int us=face<2?18:1;
        const int vs=face>=2&&face<4?18:324;
        for(int plane=0;plane<16;++plane) {
            mask.fill(0);
            bool has=false;
            const int base=343+plane*ps;
            for(int v=0;v<16;++v) {
                int index=base+v*vs;
                for(int u=0;u<16;++u,index+=us) {
                    const int material=voxels[index];
                    if(material&&voxels[index+offsets[face]]==0) {
                        mask[v*16+u]=material;
                        ++out.exposed;
                        has=true;
                    }
                }
            }
            if(!has) continue;
            for(int v=0;v<16;++v) for(int u=0;u<16;++u) {
                const int material=mask[v*16+u];
                if(!material) continue;
                int w=1,h=1;
                while(u+w<16&&mask[v*16+u+w]==material) ++w;
                while(v+h<16) {
                    bool full=true;
                    for(int du=0;du<w;++du) if(mask[(v+h)*16+u+du]!=material) {full=false;break;}
                    if(!full) break;
                    ++h;
                }
                for(int dv=0;dv<h;++dv) for(int du=0;du<w;++du) mask[(v+dv)*16+u+du]=0;
                out.quads.push_back({face,plane,material-1,u,v,w,h});
            }
        }
    }
    return out;
}
}
