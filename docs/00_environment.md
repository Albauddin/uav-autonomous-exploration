# M0 — Development Environment

**Completed** · Next milestone **M1 — UAV Modeling and Simulation**

The [architecture and quick start](../README.md) describe the single-container development system. M0 validates the simulation and communication paths through manual flight.

## Validated configuration

| Layer | Configuration |
| --- | --- |
| Host | Windows 11, WSL2, Docker Desktop, WSLg |
| Resources | 24 GB RAM, approximately 12 GB available to WSL2, NVIDIA GeForce RTX 4060 Laptop GPU with 8 GB VRAM |
| Container | Ubuntu 24.04, ROS 2 Jazzy, Fast DDS via `rmw_fastrtps_cpp`, ROS domain 42 |
| Simulation | Gazebo Harmonic 8.15.0, PX4 X500 quadrotor |
| Flight controller | PX4 SITL v1.16.0 |
| Middleware | Micro XRCE-DDS Agent v2.4.3, `px4_msgs` from release/1.16 at `392e831c1f659429ca83902e66820d7094591410` |
| Ground station | QGroundControl v5.1.5 |

## Infrastructure decisions

The [Dockerfile](../Dockerfile) builds SITL, the agent and PX4 message definitions into the development image. It pins the PX4 and agent tags, the message commit and the QGroundControl release, and verifies the AppImage SHA-256. The ROS base tag and package repositories can change. Gazebo 8.15.0 is the observed version.

| Decision | Engineering rationale |
| --- | --- |
| Default [Compose bridge network](https://docs.docker.com/compose/how-tos/networking/) | All processes share one container network namespace. Local UDP communication needs neither host networking nor published ports. |
| Private IPC, 2 GB shared memory | Processes share container-local memory for IPC, including DDS shared-memory transport, while remaining isolated from host IPC. |
| Mesa D3D12 | [Compose](../compose.yaml) exposes `/dev/dxg`, WSL libraries and display sockets. Mesa selects the NVIDIA adapter through D3D12 for accelerated OpenGL. |
| Non-root user | Matching WSL UID/GID preserves ownership on the repository mounted at `/workspace`. The image uses the existing `ubuntu` account. Compose sets numeric IDs without remapping image-owned files. |
| PX4 Python environment | `/opt/px4-venv` isolates PX4 build dependencies from system Python and ROS 2 packages. |
| ROS 2 underlays and overlay | Interactive Bash loads `/opt/ros/jazzy`, then `/opt/px4_ros_ws/install`, then `/workspace/ros2_ws/install` if built. Project packages can change independently of the image. |
| Central launch | One launch description owns process startup, timing and the optional ground station. |

## Runtime and interfaces

Compose keeps the container running with `sleep infinity`. The [simulation launch file](../ros2_ws/src/uav_bringup/launch/simulation.launch.py) schedules the following actions relative to launch start. Timers do not check process readiness.

| Delay | Action |
| --- | --- |
| 0 s | `MicroXRCEAgent udp4 -p 8888` listens for the PX4 [uXRCE-DDS client](https://docs.px4.io/v1.16/en/middleware/uxrce_dds). The agent exposes telemetry and external control interfaces to ROS 2. |
| 2 s | Activate the PX4 virtual environment in `/opt/px4/PX4-Autopilot` and run `make -j4 px4_sitl gz_x500`. The [PX4 Gazebo target](https://docs.px4.io/v1.16/en/sim_gazebo_gz/) starts the simulator and X500. Gazebo supplies sensor data and applies actuator commands from PX4. |
| 5 s | Run `/opt/qgroundcontrol/AppRun` for MAVLink monitoring, preflight checks and manual operation if enabled. |

The only declared argument is `qgc` (default `true`). Inspect it with `ros2 launch uav_bringup simulation.launch.py --show-args`.

The separate [ros_gz_bridge](https://docs.ros.org/en/jazzy/p/ros_gz_bridge/) translates configured Gazebo Transport and ROS 2 topics. M0 tested the simulation clock. Sensor bridges require explicit configuration. RViz2 visualizes ROS 2 data. Neither tool starts automatically.

## Verification and troubleshooting

While the simulation runs, open another WSL terminal with `docker exec -it uav_exploration_dev bash` and run the following inside it. Stop the streaming rate check with Ctrl+C.

```bash
ros2 node list
ros2 topic list
ros2 topic list -t | grep /fmu/
ros2 topic hz /fmu/out/vehicle_local_position
glxinfo -B
df -h /dev/shm
```

- An idle container showed only `/parameter_events` and `/rosout`. After launch, check typed `/fmu/out/` telemetry and `/fmu/in/` control topics. Topic discovery alone does not establish command execution.
- If `uav_bringup` is missing, check the project overlay build and sourcing steps in the [quick start](../README.md#quick-start). The image builds only the PX4 message workspace with colcon.
- The verified renderer was `D3D12 (NVIDIA GeForce RTX 4060 Laptop GPU)` with OpenGL 4.6. QGroundControl explicitly uses Qt Quick software rendering, XCB and disabled MIT-SHM. Its Qt settings do not measure Gazebo acceleration.
- The running container reported a 2.0 GB `/dev/shm` filesystem. This is its capacity, independent of the WSL2 RAM allocation.

## Validation results

| M0 check | Result |
| --- | --- |
| ROS 2 publisher/subscriber | Passed |
| Gazebo–ROS 2 clock bridge | Passed |
| PX4–ROS 2 bidirectional communication | Passed |
| QGroundControl MAVLink connection and preflight checks | Passed |
| Manual takeoff, flight and landing | Passed |
| Local position rate | Approximately 100 Hz |
| Message interval standard deviation | 1.77 ms reported during M0 validation, 1.97 ms computed from consecutive bag timestamps |

The original timing measurement window and timestamp source were not recorded in the supplied artifacts. The two interval statistics cannot be directly reconciled.

### Integrated Simulation Environment

![Gazebo and QGroundControl](assets/m0/simulation_overview.png)

*Figure 1 — PX4 X500 simulation in Gazebo Harmonic alongside
QGroundControl, demonstrating successful simulation and
ground control integration.*

### Recorded flight

![X500 relative altitude over time during manual takeoff, flight and landing](../outputs/m0_hover_test/flight_profile.png)

The [analysis script](../experiments/m0_hover_analysis.py) reads [flight_01](../outputs/m0_hover_test/flight_01/metadata.yaml) and selects `/fmu/out/vehicle_local_position`. Relative altitude is the negative change in local NED z from the first sample. Times use bag timestamps relative to that sample.

| Measure | Result |
| --- | ---: |
| Position samples | 8,199 |
| Recorded duration | 81.98 s |
| Maximum relative altitude | 3.004 m |
| Hover window | 32–62 s |
| Mean hover altitude | 2.9693 m |
| Hover altitude RMSE against 3.0 m | 0.0329 m |
| Hover altitude standard deviation | 0.0119 m |

The operator intentionally moved the vehicle horizontally during the recording. Horizontal deviation from the mean position therefore cannot represent stationary hover accuracy.

To reproduce the altitude statistics and regenerate the existing PNG, run `python3 /workspace/experiments/m0_hover_analysis.py` inside the container with the recording mounted. The script does not compute interval statistics.

Custom autonomous offboard flight remains unvalidated and belongs to a later milestone.

## Lessons Learned

**Validated** means an M0 check or recording demonstrated the stated behavior. **Applied** identifies a technique used in the implementation. **Introductory** covers concepts studied to understand the system without a corresponding practical test.

### Development environment

| Topic | Transferable engineering lesson | M0 experience |
| --- | --- | --- |
| Docker images and containers | Image layers capture build steps. A container adds a writable layer that survives stops but is lost on removal. Bind mounts keep source and recordings on the host across container replacement. | **Applied.** Version pins improve build reproducibility. The repository mount preserves flight data independently of the container lifecycle. |
| Docker networking | A bridge gives the container its own network namespace. Loopback reaches processes in that namespace. Host networking shares the host network stack. Moving a service to another container changes which address its peers must use. | **Applied.** PX4 and the agent share a container, so local UDP traffic on port 8888 needs no published host port. Host networking was not benchmarked. |
| Inter-process communication | Private IPC isolates System V IPC resources from the host. Host IPC shares the host namespace. Processes can exchange data through shared memory to reduce copying. A tmpfs capacity limit does not reserve that amount of RAM up front. | **Validated.** The private configuration exposed 2 GB at `/dev/shm`. The capacity check did not measure peak usage or prove which DDS transport carried a message. |
| GPU acceleration | WSL2 exposes the Windows GPU to Linux. Mesa translates OpenGL calls through D3D12 for hardware rendering. Software rendering runs graphics work on the CPU. Check the renderer as well as the API version. | **Validated.** `glxinfo -B` identified the RTX 4060 and OpenGL 4.6. QGroundControl separately selects software rendering for Qt Quick. |
| Linux permissions | Root can install system dependencies. A non-root process creates files under its numeric UID and GID, which also govern ownership on Linux bind mounts. | **Applied.** The development user and WSL account use 1000:1000, keeping generated workspace files editable from WSL. |
| Software compilation | CMake configures a build directory. A build tool such as Make schedules compilation and linking. Parallel jobs trade memory for build speed. Installing libraries makes them available outside the build tree. | **Applied.** The agent uses a separate CMake build directory, four parallel jobs, installation and `ldconfig`. Make invokes the PX4 SITL target. |
| Python environments | A virtual environment isolates Python packages and selects an interpreter through the shell environment. This lets build tools and ROS packages use different dependency sets. | **Applied.** The PX4 launch subprocess activates `/opt/px4-venv`, leaving ROS 2 tools on system Python. |

### ROS 2 and communication

| Topic | Transferable engineering lesson | M0 experience |
| --- | --- | --- |
| ROS 2 fundamentals | Nodes publish and subscribe to typed messages on named topics. Domain IDs separate discovery groups. Compatible quality of service (QoS) settings determine whether endpoints can exchange data. | **Validated.** Publisher/subscriber communication worked in domain 42. The bag metadata records best-effort reliability and transient-local durability for PX4 publishers. |
| ROS 2 workspaces | Packages group code and dependencies. `colcon` builds packages in dependency order. Sourcing an overlay adds its installed packages to the environment established by its underlays. | **Applied.** Jazzy and `px4_msgs` provide the underlays. The project overlay makes `uav_bringup` discoverable without rebuilding those dependencies. |
| Robotics middleware | Middleware lets independently running components exchange typed data without embedding peer-specific connection logic in each application. Bridges translate between communication systems. | **Validated.** The XRCE-DDS agent supported two-way PX4–ROS 2 communication. A separate Gazebo bridge delivered simulation time to ROS 2. |
| Communication protocols | TCP provides a reliable, ordered byte stream. UDP sends datagrams without delivery or ordering guarantees. DDS adds data-centric publish/subscribe and QoS. XRCE-DDS gives constrained clients access to DDS through an agent. MAVLink defines vehicle messages and commands. | **Applied.** PX4 used XRCE-DDS over UDP for ROS 2 and MAVLink for QGroundControl. The comparisons below are **introductory**. |

MQTT typically routes published messages through a broker over TCP. Hardware interfaces address a different part of a robot's communication path. UART carries asynchronous serial data, SPI uses a clock and device-select signals, I²C addresses devices on a shared two-wire bus, and CAN arbitrates access to a shared bus using message identifiers. M0 did not test these alternatives.

### Flight system and integration

| Topic | Transferable engineering lesson | M0 experience |
| --- | --- | --- |
| Flight controller architecture | PX4 is flight-control software. Pixhawk-class hardware commonly runs it on an STM32 microcontroller for time-critical estimation and control. A companion computer can run higher-level perception and planning and send setpoints to the controller. | **Introductory.** SITL exposed the software boundary between PX4 and ROS 2. Physical hardware integration and autonomous offboard control remain unvalidated. |
| Software-in-the-loop simulation | Flight-control software closes a feedback loop with a physics simulator. Simulated sensor readings drive controller outputs, which change the simulated vehicle's motion and subsequent measurements. | **Validated.** PX4 and Gazebo completed manual takeoff, flight and landing with the X500. This establishes simulated operation only. |
| Ground control stations | Telemetry gives the operator vehicle state. Flight modes determine how the controller interprets commands. Preflight checks assess readiness, and arming enables actuator operation. | **Validated.** QGroundControl connected to PX4, reported successful preflight checks and supported the manual flight exercise. |
| Robotics system orchestration | ROS 2 launch descriptions coordinate independent processes, arguments and environments. A startup delay specifies when to start a process. Readiness requires a separate observation. | **Applied.** The launch starts the agent immediately, schedules PX4 at 2 s and optionally starts QGroundControl at 5 s. Topic traffic provides a separate communication check. |

### Measurement and debugging

**Robotics data analysis — Validated.** ROS bags preserve serialized messages and timestamps for repeatable analysis. Deserializing `VehicleLocalPosition` made it possible to estimate sampling frequency from the mean interval and compare altitude with a 3 m target. RMSE includes target offset, while standard deviation measures spread around the observed mean. The 2.9693 m mean helps explain why RMSE exceeded the standard deviation. Intentional lateral motion ruled out a stationary horizontal hover assessment.

**System debugging — Validated and introductory.** Start with the observable symptom and test one boundary at a time. M0 used ROS 2 CLI checks for discovery and message rates, `glxinfo` for rendering and `df` for shared-memory capacity. The following diagnostic tools extend that approach. The available evidence does not establish a specific fault diagnosed with them.

| Tool | Question it can answer |
| --- | --- |
| `ss` | Is a process bound to the expected UDP port in this network namespace? |
| `tcpdump` | Are packets reaching the expected interface and port? |
| `strace` | Which system call failed, and what error did the kernel return? |
| `ldd` | Can the dynamic loader resolve a trusted executable's shared libraries? |
