#include "greedy_kernel.hpp"
#include <algorithm>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/vector3i.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>

namespace godot {
class OutpostNativeMesher : public RefCounted {
    GDCLASS(OutpostNativeMesher, RefCounted)
protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("contract_version"), &OutpostNativeMesher::contract_version);
        ClassDB::bind_method(D_METHOD("build_greedy", "padded"), &OutpostNativeMesher::build_greedy);
        ClassDB::bind_method(D_METHOD("build_packed", "padded", "palette", "profiles"), &OutpostNativeMesher::build_packed);
    }
public:
    int contract_version() const { return 2; }
    // Physical greedy quads have uniform AO=255. The City Lab's
    // independently shaded AO quads continue through its existing path.
    Dictionary build_packed(const PackedByteArray &padded, const PackedColorArray &palette, const PackedInt32Array &profiles) const {
        Dictionary result;
        if (padded.size()!=5832 || palette.size()==0 || palette.size()!=profiles.size()) return result;
        outpost::Padded voxels{};
        std::copy_n(padded.ptr(),voxels.size(),voxels.begin());
        const auto geometry=outpost::greedy(voxels);
        for(const auto &q:geometry.quads) if(q[2]<0 || q[2]>=palette.size()) return result;
        PackedInt32Array records,indices;
        PackedVector3Array vertices,normals;
        PackedColorArray colors;
        PackedVector2Array uv,uv2;
        const int64_t count=geometry.quads.size();
        records.resize(count*7);
        vertices.resize(count*4); normals.resize(count*4); colors.resize(count*4);
        uv.resize(count*4); uv2.resize(count*4); indices.resize(count*6);
        auto *rp=records.ptrw(); auto *vp=vertices.ptrw(); auto *np=normals.ptrw();
        auto *cp=colors.ptrw(); auto *up=uv.ptrw(); auto *u2p=uv2.ptrw(); auto *ip=indices.ptrw();
        constexpr int forward[]={0,1,2,0,2,3};
        constexpr int reversed[]={0,2,1,0,3,2};
        const Vector3 face_normals[]={Vector3(1,0,0),Vector3(-1,0,0),Vector3(0,1,0),Vector3(0,-1,0),Vector3(0,0,1),Vector3(0,0,-1)};
        const Vector2 corners[]={Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)};
        for(int64_t i=0;i<count;++i) {
            const auto &q=geometry.quads[i];
            std::copy(q.begin(),q.end(),rp+i*7);
            const int face=q[0],plane=q[1]+(q[0]%2==0),material=q[2];
            Color color=palette[material]; color.a=1.0;
            for(int j=0;j<4;++j) {
                const int u=q[3]+((j==1||j==2)?q[5]:0);
                const int v=q[4]+(j>=2?q[6]:0);
                vp[i*4+j]=face<2?Vector3(plane,v,u):face<4?Vector3(u,plane,v):Vector3(u,v,plane);
                np[i*4+j]=face_normals[face]; cp[i*4+j]=color; up[i*4+j]=corners[j];
                u2p[i*4+j]=Vector2(profiles[material],0);
            }
            // Same clockwise winding test as city_lab_mesher.gd.
            const bool flip=(vp[i*4+1]-vp[i*4]).cross(vp[i*4+2]-vp[i*4]).dot(face_normals[face])>0;
            const int *order=flip?reversed:forward;
            for(int j=0;j<6;++j) ip[i*6+j]=int32_t(i*4+order[j]);
        }
        result["records"]=records; result["exposed"]=geometry.exposed;
        result["vertices"]=vertices; result["normals"]=normals; result["colors"]=colors;
        result["uv"]=uv; result["uv2"]=uv2; result["indices"]=indices;
        return result;
    }

    Dictionary build_greedy(const PackedByteArray &padded) const {
        Dictionary result;
        if (padded.size() != 5832) return result;
        outpost::Padded voxels{};
        std::copy_n(padded.ptr(), voxels.size(), voxels.begin());
        const auto geometry = outpost::greedy(voxels);
        Array quads;
        quads.resize(geometry.quads.size());
        for (size_t i=0;i<geometry.quads.size();++i) {
            const auto &q=geometry.quads[i];
            Array row;
            row.resize(5);
            row[0]=Vector3i(q[0],q[1],q[2]);
            row[1]=q[3]; row[2]=q[4]; row[3]=q[5]; row[4]=q[6];
            quads[i]=row;
        }
        result["quads"]=quads;
        result["exposed"]=geometry.exposed;
        return result;
    }
};
void initialize_outpost(ModuleInitializationLevel level) {
    if (level==MODULE_INITIALIZATION_LEVEL_SCENE) ClassDB::register_class<OutpostNativeMesher>();
}
void uninitialize_outpost(ModuleInitializationLevel) {}
}
extern "C" {
GDExtensionBool GDE_EXPORT outpost_mesher_init(GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
    godot::GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
    init.register_initializer(godot::initialize_outpost);
    init.register_terminator(godot::uninitialize_outpost);
    init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
}
