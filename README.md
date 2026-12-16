# uav-autonomous-exploration

Autonomous UAV Exploration and 3D Mapping is a simulation-first project built around the PX4 X500 quadrotor. **M0 is complete.** The environment supports manual simulated flight, ROS 2 telemetry and recorded flight analysis. Custom autonomous offboard flight remains unvalidated.

## Architecture

```mermaid
flowchart LR
    G[Gazebo Harmonic] <-->|Simulated sensors and actuator commands| P[PX4 SITL]
    P <-->|XRCE-DDS over UDP| A[Micro XRCE-DDS Agent]
    A <-->|Telemetry and external control via DDS| R[ROS 2 Jazzy]
    P <-->|MAVLink| Q[QGroundControl]
    G <-->|Simulation and sensor topics| B[ros_gz_bridge]
    B <--> R
    R -->|Visualization| V[RViz2]
```

Gazebo simulates the vehicle and its environment. PX4 runs the flight controller. The agent connects PX4 to ROS 2, while QGroundControl provides the operator interface. The Gazebo bridge and RViz2 run separately when needed.

## Quick start

From the repository root in WSL2 with Docker Desktop, WSLg and GPU access enabled, check that `.env` defines `HOST_UID` and `HOST_GID` matching `id -u` and `id -g`. The tested setup uses 1000 for both.

```bash
docker compose build
docker compose up -d
docker exec -it uav_exploration_dev bash
```

On a fresh checkout, build and source the project overlay once inside the container.

```bash
cd /workspace/ros2_ws
colcon build --symlink-install
source install/local_setup.bash
cd /workspace
```

Start the simulation inside the container. Subsequent interactive shells source the built overlay automatically.

```bash
ros2 launch uav_bringup simulation.launch.py
```

The launch starts the XRCE-DDS agent, PX4 SITL with Gazebo and the X500, then QGroundControl. Append `qgc:=false` to skip the ground station. Press Ctrl+C to stop the launch.

## Roadmap

| Milestone | Status | Scope |
| --- | --- | --- |
| M0 — Development Environment | Complete | [Stack, launch details, verification and flight profile](docs/00_environment.md) |
| M1 — UAV Modeling and Simulation | Next | UAV modeling and simulation |

Later work includes custom offboard flight validation, autonomous exploration and 3D mapping.
