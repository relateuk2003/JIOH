#!/bin/bash
# mk.sh Name -> writes Name.tscn pointing at Name.gd
n=$1
cat > "$(dirname "$0")/$n.tscn" <<T
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/qa/$n.gd" id="1"]

[node name="$n" type="Node"]
script = ExtResource("1")
T
