from launch import LaunchDescription
from launch.actions import (
    DeclareLaunchArgument,
    ExecuteProcess,
    TimerAction,
)
from launch.conditions import IfCondition
from launch.substitutions import LaunchConfiguration


def generate_launch_description():

    # Application paths
    px4_path = "/opt/px4/PX4-Autopilot"
    qgc_path = "/opt/qgroundcontrol"

    # Launch arguments
    qgc_enabled = LaunchConfiguration("qgc")

    qgc_argument = DeclareLaunchArgument(
        "qgc",
        default_value="true",
        description="Launch QGroundControl"
    )

    # Micro XRCE-DDS Agent
    agent = ExecuteProcess(
        cmd=[
            "MicroXRCEAgent",
            "udp4",
            "-p",
            "8888"
        ],
        name="xrce_agent",
        output="screen"
    )

    # PX4 SITL and Gazebo
    px4 = ExecuteProcess(
        cmd=[
            "bash",
            "-c",
            "source /opt/px4-venv/bin/activate && "
            "exec make -j4 px4_sitl gz_x500"
        ],
        cwd=px4_path,
        name="px4_sitl",
        output="screen",
        emulate_tty=True
    )

    # QGroundControl
    qgc = ExecuteProcess(
        cmd=[
            "env",
            "QT_QUICK_BACKEND=software",
            "QT_X11_NO_MITSHM=1",
            "QT_QPA_PLATFORM=xcb",
            "./AppRun"
        ],
        cwd=qgc_path,
        name="qgroundcontrol",
        output="screen",
        condition=IfCondition(qgc_enabled)
    )

    # Startup sequence
    delayed_px4 = TimerAction(
        period=2.0,
        actions=[px4]
    )

    delayed_qgc = TimerAction(
        period=5.0,
        actions=[qgc]
    )

    return LaunchDescription([
        qgc_argument,
        agent,
        delayed_px4,
        delayed_qgc
    ])
