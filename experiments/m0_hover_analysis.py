import rosbag2_py
import numpy as np
import matplotlib.pyplot as plt

from rclpy.serialization import deserialize_message
from px4_msgs.msg import VehicleLocalPosition


BAG_PATH = "/workspace/outputs/m0_hover_test/flight_01"
OUTPUT_PATH = "/workspace/outputs/m0_hover_test"


# 1. Initialize ROS Bag reader
reader = rosbag2_py.SequentialReader()

storage_options = rosbag2_py.StorageOptions(
    uri=BAG_PATH,
    storage_id="mcap"
)

converter_options = rosbag2_py.ConverterOptions("", "")

reader.open(storage_options, converter_options)


# 2. Extract position measurements
positions = []
timestamps = []

while reader.has_next():

    topic, data, timestamp = reader.read_next()

    if topic != "/fmu/out/vehicle_local_position":
        continue

    msg = deserialize_message(
        data,
        VehicleLocalPosition
    )

    positions.append([msg.x, msg.y, msg.z])
    timestamps.append(timestamp)


# 3. Convert to NumPy arrays
positions = np.array(positions)
timestamps = np.array(timestamps)

if len(positions) == 0:
    raise RuntimeError("No position measurements found")


# 4. Convert timestamps and coordinates
time_s = (timestamps - timestamps[0]) / 1e9

# NED downward position to relative altitude
altitude = -(positions[:, 2] - positions[0, 2])


# 5. Print basic statistics
print(f"Samples: {len(positions)}")
print(f"Duration: {time_s[-1]:.2f} s")
print(f"Maximum altitude: {np.max(altitude):.3f} m")


# 6. Visualize flight profile
plt.figure(figsize=(12, 5))
plt.plot(time_s, altitude)
plt.xlabel("Time (s)")
plt.ylabel("Relative altitude (m)")
plt.title("UAV Flight Profile")
plt.grid(True)
plt.tight_layout()

plt.savefig(
    f"{OUTPUT_PATH}/flight_profile.png",
    dpi=150
)

plt.close()

print("Flight profile saved successfully.")

# Select stable hovering interval
hover_mask = (time_s >= 32.0) & (time_s <= 62.0)

hover_positions = positions[hover_mask]
hover_altitude = altitude[hover_mask]

# Mean horizontal position
mean_xy = np.mean(hover_positions[:, :2], axis=0)

# Horizontal deviation from mean position
horizontal_error = np.linalg.norm(
    hover_positions[:, :2] - mean_xy,
    axis=1
)

# Altitude error relative to target
altitude_error = hover_altitude - 3.0
altitude_rmse = np.sqrt(np.mean(altitude_error ** 2))

print("\n--- Hovering Analysis ---")
print(f"Samples: {len(hover_positions)}")
print(f"Mean altitude: {np.mean(hover_altitude):.4f} m")
print(f"Altitude RMSE: {altitude_rmse:.4f} m")
print(f"Altitude std: {np.std(hover_altitude):.4f} m")
print(f"Mean horizontal deviation: {np.mean(horizontal_error):.4f} m")
print(f"Max horizontal deviation: {np.max(horizontal_error):.4f} m")