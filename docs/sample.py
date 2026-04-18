import time

from pynq import MMIO, Overlay

base = Overlay("./top_level.bit")

BASE_ADDRESS = 0x4000_0000
ADDRESS_RANGE = 0x0000_0FFF

REG_HUM = 0x00
REG_TEMP = 0x04
REG_CHECKSUM = 0x08
REG_CONTROL = 0x0C

dht22 = MMIO(BASE_ADDRESS, ADDRESS_RANGE)

# Set Control
dht22.write(REG_CONTROL, 1)

# Wait for the measurement to complete
time.sleep(1)

# Read the humidity, temperature, and checksum values
hum = dht22.read(REG_HUM) / 10.0
temp = dht22.read(REG_TEMP) / 10.0
check = dht22.read(REG_CHECKSUM)

print(f"Humidity: {hum}%")
print(f"Temperature: {temp}°C")
print(f"Checksum: {check}")
print(f"Control: {dht22.read(REG_CONTROL)}")
