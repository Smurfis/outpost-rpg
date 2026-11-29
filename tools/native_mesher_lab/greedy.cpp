// Standalone reference kernel for research only; no Godot ABI or game integration.
#include <array>
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <vector>
using Quad=std::array<int,7>;
using Padded=std::array<std::uint8_t,5832>;
struct Result { int exposed=0; std::vector<Quad> quads; };
Result greedy(const Padded& voxels) {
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
std::uint32_t read_u32(std::istream& in) {
    std::array<unsigned char,4> bytes{};
    if(!in.read(reinterpret_cast<char*>(bytes.data()),4)) throw std::runtime_error("truncated fixture");
    return std::uint32_t(bytes[0])|(std::uint32_t(bytes[1])<<8)|(std::uint32_t(bytes[2])<<16)|(std::uint32_t(bytes[3])<<24);
}
int main(int argc,char** argv) {
    try {
        if(argc!=2) throw std::runtime_error("usage: native_greedy fixture.bin");
        std::ifstream in(argv[1],std::ios::binary);
        if(read_u32(in)!=0x4f555450) throw std::runtime_error("bad fixture magic");
        auto cases=read_u32(in);
        if(cases==0||cases>32) throw std::runtime_error("invalid case count");
        for(unsigned c=0;c<cases;++c) {
            Padded voxels{};
            if(!in.read(reinterpret_cast<char*>(voxels.data()),voxels.size())) throw std::runtime_error("truncated voxels");
            auto exposed=read_u32(in),count=read_u32(in);
            if(count>24576) throw std::runtime_error("invalid quad count");
            std::vector<Quad> expected(count);
            for(auto& quad:expected) for(auto& n:quad) n=int(read_u32(in));
            auto result=greedy(voxels);
            if(result.exposed!=int(exposed)||result.quads!=expected) throw std::runtime_error("quad or exposed-face parity failed");
            std::size_t checksum=0;
            auto start=std::chrono::steady_clock::now();
            constexpr int iterations=200;
            for(int i=0;i<iterations;++i) {
                auto sample=greedy(voxels);
                checksum+=sample.quads.size()+std::size_t(sample.exposed);
            }
            auto us=std::chrono::duration<double,std::micro>(std::chrono::steady_clock::now()-start).count()/iterations;
            std::cout<<"NATIVE GREEDY case="<<c<<" quads="<<count<<" native_us="<<us<<" checksum="<<checksum<<'\n';
        }
        if(in.peek()!=std::char_traits<char>::eof()) throw std::runtime_error("unexpected trailing fixture data");
        std::cout<<"NATIVE GREEDY RESULT: 0 failures\n";
        return 0;
    } catch(const std::exception& e) {std::cerr<<e.what()<<'\n';return 1;}
}
