import QtQuick
import QtTest
import "../../../modules/hardware/GpuUsers.js" as GpuUsers

// Who uses the NVIDIA card: why it is awake, and a failed answer is not "nobody".
TestCase {
    name: "GpuUsers"

    function read(fields: var): var {
        return GpuUsers.parse(0, JSON.stringify(Object.assign({ card: "RTX", status: "active", displays: [], users: [] }, fields)));
    }
    readonly property var game: ({ pid: 42, name: "juego", mine: true, start_ticks: 7, vram_mib: 2150 })

    function test_the_reason() {
        compare(GpuUsers.verdict(read({ status: "suspended" })), "En reposo: nadie la usa.");
        compare(GpuUsers.verdict(read({ status: "suspended", users: [game] })), "En reposo, aunque estos programas la tienen abierta.");
        compare(GpuUsers.verdict(read({ users: [game] })), "Despierta: la tienen abierta estos programas.");
        compare(GpuUsers.verdict(read({})), "Despierta, sin ningún programa que la tenga abierta.");
        compare(GpuUsers.verdict(read({ displays: ["HDMI-A-1", "DP-1"], users: [game] })),
            "Despierta: dibuja HDMI-A-1 y DP-1. No puede dormir mientras siga conectado.");
    }

    function test_a_failure_is_not_nobody() {
        for (const [code, text] of [[1, '{"card":"RTX","users":[]}'], [0, ""], [0, "null"], [0, '{"card":"RTX"}']]) {
            compare(GpuUsers.parse(code, text).state, "error");
            compare(GpuUsers.verdict(GpuUsers.parse(code, text)), "");
        }
        compare(GpuUsers.parse(0, '{"card":null,"users":[]}').state, "absent");
        compare(read({ users: [game, null, { pid: "x", name: "y" }] }).users.length, 1);
    }

    function test_each_program() {
        compare(GpuUsers.detail(game), "2.1 GiB de VRAM · PID 42");
        compare(GpuUsers.detail({ pid: 9, name: "ollama", mine: false, vram_mib: 900 }), "900 MiB de VRAM · PID 9 · De otro usuario");
        compare(GpuUsers.detail({ pid: 9, name: "x", mine: true, vram_mib: null }), "PID 9");
        verify(GpuUsers.has(read({ users: [game] }), "jue") && !GpuUsers.has(read({ users: [game] }), "ollama"));
    }

    function test_what_ollama_answered() {
        compare(GpuUsers.freed(0, '{"outcome":"ok","models":["llama3:8b","qwen:4b"]}'), "Ollama soltó llama3:8b y qwen:4b");
        compare(GpuUsers.freed(0, '{"outcome":"none","models":[]}'), "Ollama no tenía ningún modelo cargado");
        compare(GpuUsers.freed(1, '{"outcome":"failed"}'), "Ollama no respondió");
        compare(GpuUsers.freed(1, ""), "Ollama no respondió");
    }
}
