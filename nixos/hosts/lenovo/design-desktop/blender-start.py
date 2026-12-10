# Run by Blender at start (--python): enable the MCP addon and open its server on 127.0.0.1:9876,
# so the agent can drive the Blender that is already open on the desktop.
import bpy


def _start():
    try:
        bpy.ops.preferences.addon_enable(module="blender_mcp")
        # First run only: no welcome splash / quick-setup on later starts.
        bpy.context.preferences.view.show_splash = False
        bpy.ops.wm.save_userpref()
        scene = bpy.context.scene
        scene.blendermcp_port = 9876
        if not getattr(scene, "blendermcp_server_running", False):
            bpy.ops.blendermcp.start_server()
        print("blender-start: MCP server up on port", scene.blendermcp_port)
    except Exception as exc:  # the addon may need a moment to register
        print("blender-start: retrying:", exc)
        return 3.0
    return None


bpy.app.timers.register(_start, first_interval=4.0)
