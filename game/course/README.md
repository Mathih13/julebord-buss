# M1 encounters

Run these from the repository root after rebuilding the city.

```sh
python tools/build_course.py
godot --headless --audio-driver Dummy --path game --import
godot --headless --audio-driver Dummy --path game --script ../tools/course_views.gd -- --sound-off
```

The generator reads the 10 m route samples, elevations, stop chainages and tunnel intervals. It writes only `game/data/course.json`. Rows give the distance along the baked 3D route, metres right of the line (negative means left) and kind. Pairs sharing a distance are mutually exclusive. The game samples position, height and heading from the live curve. The legacy course inside the city data is ignored.

The audit checks each anchor against road and deck collision, tests an enclosing box against walls and checks 95 m of overhead clearance after each ramp. It returns a nonzero exit code on a problem. To inspect visibility, run the same tour in a window at 151 km/t.

```sh
godot --audio-driver Dummy --fixed-fps 60 --path game --script ../tools/course_views.gd -- --frames=/tmp/m1-views
```

The new models use the existing vertex colour materials. Rebuild them separately with `blender --background --factory-startup --python tools/build_course_models.py`. The five new cues are part of the regular effects build. Import again after rebuilding assets.

## Balance checks

```sh
godot --headless --audio-driver Dummy --fixed-fps 8 --path game --script ../tools/drive_course.gd -- --sound-off 0 1 8
```

The final arguments select vehicle (0 standard, 1 mini, 2 articulated), skill (0 beginner, 1 average, 2 good) and seed count. The renderer advances at 8 frames per simulated second while physics runs at 60 Hz. The harness uses the game's collision world, steering, jumps, traffic and scoring. It seeds missed stops, braking errors, steering noise, item choices and drift attempts. It recovers after three seconds without progress. It skips the menu, camera and score submission. The baseline harness at commit `9e0b7a7` runs against the previous course.

Each RUN line gives boarding including precision and doubles, drift, air, finish, signed losses, total score, extra seconds, crashes, stops, distance and recoveries. Crashes covered by a Christmas pass still count as crashes. The drivers know the route and can read item positions directly, so these runs measure relative balance and cannot establish human reaction time.
