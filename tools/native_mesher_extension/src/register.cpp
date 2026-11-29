#include "greedy_kernel.hpp"
#include <algorithm>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/vector3i.hpp>

namespace godot {
class OutpostNativeMesher : public RefCounted {
    GDCLASS(OutpostNativeMesher, RefCounted)
protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("contract_version"), &OutpostNativeMesher::contract_version);
        ClassDB::bind_method(D_METHOD("build_greedy", "padded"), &OutpostNativeMesher::build_greedy);
    }
public:
    int contract_version() const { return 1; }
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
