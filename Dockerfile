FROM ros:jazzy-ros-base

SHELL ["/bin/bash", "-c"]

ENV DEBIAN_FRONTEND=noninteractive

ARG PX4_VERSION=v1.16.0
ARG XRCE_AGENT_VERSION=v2.4.3

# Development tools
RUN apt-get update && apt-get install -y \
    build-essential \
    cmake \
    ninja-build \
    git \
    curl \
    wget \
    nano \
    vim \
    less \
    htop \
    tree \
    tmux \
    iputils-ping \
    net-tools \
    iproute2 \
    python3-pip \
    python3-venv \
    python3-colcon-common-extensions \
    python3-rosdep \
    python3-vcstool \
    && rm -rf /var/lib/apt/lists/*

# ROS 2 and Gazebo Harmonic
RUN apt-get update && apt-get install -y \
    ros-jazzy-desktop \
    ros-jazzy-ros-gz \
    ros-jazzy-tf2-tools \
    ros-jazzy-cv-bridge \
    ros-jazzy-image-transport \
    ros-jazzy-pcl-ros \
    ros-jazzy-rmw-fastrtps-cpp \
    && rm -rf /var/lib/apt/lists/*

# Numerical computation and computer vision
RUN apt-get update && apt-get install -y \
    python3-numpy \
    python3-scipy \
    python3-opencv \
    python3-matplotlib \
    && rm -rf /var/lib/apt/lists/*

# Graphics and diagnostic tools
RUN apt-get update && apt-get install -y \
    mesa-utils \
    libgl1-mesa-dri \
    libgl1 \
    x11-apps \
    vulkan-tools \
    tcpdump \
    strace \
    && rm -rf /var/lib/apt/lists/*

# QGroundControl runtime dependencies
RUN apt-get update && apt-get install -y \
    libxcb-xinerama0 \
    libxkbcommon-x11-0 \
    libxcb-cursor0 \
    libpipewire-0.3-0 \
    && rm -rf /var/lib/apt/lists/*

# PX4 SITL build dependencies
RUN apt-get update && apt-get install -y \
    ccache \
    gdb \
    rsync \
    zip \
    unzip \
    pkg-config \
    libeigen3-dev \
    libopencv-dev \
    libxml2-dev \
    libxml2-utils \
    libprotobuf-dev \
    protobuf-compiler \
    && rm -rf /var/lib/apt/lists/*

# PX4 isolated Python environment
RUN python3 -m venv /opt/px4-venv \
    && /opt/px4-venv/bin/pip install --upgrade pip setuptools wheel \
    && curl -fsSL \
       https://raw.githubusercontent.com/PX4/PX4-Autopilot/${PX4_VERSION}/Tools/setup/requirements.txt \
       -o /tmp/px4-requirements.txt \
    && /opt/px4-venv/bin/pip install \
       -r /tmp/px4-requirements.txt \
    && rm /tmp/px4-requirements.txt

# Micro XRCE-DDS Agent
RUN git clone \
    --branch ${XRCE_AGENT_VERSION} \
    --depth 1 \
    https://github.com/eProsima/Micro-XRCE-DDS-Agent.git \
    /tmp/Micro-XRCE-DDS-Agent \
    && cmake -S /tmp/Micro-XRCE-DDS-Agent \
             -B /tmp/Micro-XRCE-DDS-Agent/build \
    && cmake --build /tmp/Micro-XRCE-DDS-Agent/build --parallel 4 \
    && cmake --install /tmp/Micro-XRCE-DDS-Agent/build \
    && ldconfig \
    && rm -rf /tmp/Micro-XRCE-DDS-Agent

# PX4 Autopilot source code
RUN mkdir -p /opt/px4 \
    && git clone \
       --branch ${PX4_VERSION} \
       --recursive \
       https://github.com/PX4/PX4-Autopilot.git \
       /opt/px4/PX4-Autopilot \
    && chown -R ubuntu:ubuntu /opt/px4

# PX4 ROS 2 message definitions
ARG PX4_MSGS_COMMIT=392e831c1f659429ca83902e66820d7094591410

RUN mkdir -p /opt/px4_ros_ws/src \
    && git clone \
       --branch release/1.16 \
       https://github.com/PX4/px4_msgs.git \
       /opt/px4_ros_ws/src/px4_msgs \
    && git -C /opt/px4_ros_ws/src/px4_msgs \
       checkout ${PX4_MSGS_COMMIT} \
    && chown -R ubuntu:ubuntu /opt/px4_ros_ws

# QGroundControl installation
ARG QGC_VERSION=v5.1.5
ARG QGC_SHA256=9a47e4cf269d9e4f897f582f6b19aa7ebf1e9e67c9d68a532a45b541354bc344

RUN mkdir -p /opt/qgroundcontrol \
    && cd /tmp \
    && curl -fsSL \
       https://github.com/mavlink/qgroundcontrol/releases/download/${QGC_VERSION}/QGroundControl-x86_64.AppImage \
       -o QGroundControl.AppImage \
    && echo "${QGC_SHA256}  QGroundControl.AppImage" | sha256sum -c - \
    && chmod +x QGroundControl.AppImage \
    && ./QGroundControl.AppImage --appimage-extract \
    && cp -a squashfs-root/. /opt/qgroundcontrol/ \
    && chmod -R a+rX /opt/qgroundcontrol \
    && rm -rf /tmp/squashfs-root /tmp/QGroundControl.AppImage

# Use the existing non-root development user
USER ubuntu

ENV HOME=/home/ubuntu

# Build PX4 ROS 2 messages
RUN source /opt/ros/jazzy/setup.bash \
    && cd /opt/px4_ros_ws \
    && CMAKE_BUILD_PARALLEL_LEVEL=4 colcon build \
       --packages-select px4_msgs \
       --merge-install

# Compile PX4 SITL
RUN source /opt/ros/jazzy/setup.bash \
    && source /opt/px4-venv/bin/activate \
    && cd /opt/px4/PX4-Autopilot \
    && make -j4 px4_sitl

# ROS 2 base environment
RUN echo "source /opt/ros/jazzy/setup.bash" >> ~/.bashrc

# PX4 ROS 2 dependency workspace
RUN echo "source /opt/px4_ros_ws/install/local_setup.bash" >> ~/.bashrc

# Project ROS 2 workspace
RUN echo 'if [ -f /workspace/ros2_ws/install/local_setup.bash ]; then source /workspace/ros2_ws/install/local_setup.bash; fi' >> ~/.bashrc

WORKDIR /workspace

CMD ["bash"]


