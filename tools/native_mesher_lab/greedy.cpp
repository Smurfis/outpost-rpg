// Standalone reference kernel for research only; no Godot ABI or game integration.
#include <array>
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <vector>
#include "../native_mesher_extension/src/greedy_kernel.hpp"
using namespace outpost;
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
