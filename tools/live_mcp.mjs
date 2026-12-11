import { copyFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { GodotBridge } from "D:/ZProjects/godot-mcp/server/build/godot-bridge.js";

const bridge = new GodotBridge(6505);
const shotDir = "D:/ZProjects/jade-vanguard/tools/_shots";
bridge.start();

function waitConnected(ms) {
  return new Promise((resolve, reject) => {
    const start = Date.now();
    const timer = setInterval(() => {
      if (bridge.connected) {
        clearInterval(timer);
        resolve();
      } else if (Date.now() - start > ms) {
        clearInterval(timer);
        reject(new Error("Godot editor did not connect on port 6505"));
      }
    }, 200);
  });
}

function slim(value) {
  if (Array.isArray(value)) return value.map(slim);
  if (value && typeof value === "object") {
    const out = {};
    for (const [key, item] of Object.entries(value)) {
      if (key === "base64") {
        out.base64 = item ? `<${String(item).length} chars>` : "";
      } else {
        out[key] = slim(item);
      }
    }
    return out;
  }
  return value;
}

async function call(method, params = {}) {
  const result = await bridge.call(method, params);
  console.log(`\n## ${method}`);
  console.log(JSON.stringify(slim(result), null, 2).slice(0, 4000));
  return result;
}

async function saveShot(result, name) {
  const file = result?.path ?? result?.result?.path;
  if (!file) return;
  await mkdir(shotDir, { recursive: true });
  const dest = path.join(shotDir, name);
  await copyFile(file, dest);
  console.log(`saved ${dest}`);
}

try {
  await waitConnected(20000);
  console.log("connected");
  await call("open_scene", { scene_path: "res://scenes/HeroesWayStage.tscn" });
  for (const script of [
    "res://scripts/units/hero_unit.gd",
    "res://scripts/stage/heroes_way_stage.gd",
    "res://scripts/vfx/lane_fx.gd",
    "res://scripts/combat/weapon_data.gd",
  ]) {
    await call("validate_script", { script_path: script });
  }
  await call("get_editor_errors", {});
  await call("play_scene", { mode: "custom", scene_path: "res://scenes/HeroesWayStage.tscn" });
  await new Promise((r) => setTimeout(r, 1800));
  const march = await call("get_game_screenshot", {});
  await saveShot(march, "march.png");
  const names = await call("execute_game_script", {
    code: 'heroes[0].unit_name + "|" + heroes[1].unit_name + "|" + heroes[2].unit_name + "|a=" + str(heroes[0].sprite.sprite_frames.get_frame_texture("idle", 0).get_image().get_pixel(1, 1).a)',
  });
  console.log("names", JSON.stringify(slim(names)));
  const pos = await call("execute_game_script", {
    code: "str(get_viewport().get_canvas_transform() * heroes[0].global_position)",
  });
  const text = String(pos?.result ?? pos?.result?.result ?? "");
  const match = text.match(/-?\d+(\.\d+)?/g) || [];
  const x = Number(match[0] ?? 400);
  const y = Number(match[1] ?? 400);
  console.log("screen", x, y);
  await call("simulate_sequence", {
    events: [
      { type: "mouse_button", x, y: y - 80, pressed: true },
      { type: "mouse_move", x: x - 160, y: y - 80 },
      { type: "mouse_button", x: x - 160, y: y - 80, pressed: false },
    ],
  });
  await new Promise((r) => setTimeout(r, 400));
  await call("execute_game_script", {
    code: '"drag=" + str(heroes[0].use_manual) + " x=" + str(heroes[0].global_position.x) + " weapon=" + heroes[0].weapon.weapon_name',
  });
  await call("simulate_key", { keycode: 49, pressed: true });
  await new Promise((r) => setTimeout(r, 300));
  await call("execute_game_script", {
    code: '"stance=" + str(heroes[0].stance) + " manual=" + str(heroes[0].use_manual)',
  });
  await new Promise((r) => setTimeout(r, 7000));
  const fight = await call("get_game_screenshot", {});
  await saveShot(fight, "fight.png");
  await call("execute_game_script", { code: "str(Engine.get_frames_per_second())" });
  await call("get_output_log", { max_lines: 80 });
  await call("stop_scene", {});
  await call("get_editor_errors", {});
  console.log("\nLIVE OK");
} catch (error) {
  console.error("LIVE FAIL", error);
  process.exitCode = 1;
} finally {
  bridge.close();
  setTimeout(() => process.exit(process.exitCode ?? 0), 300);
}
