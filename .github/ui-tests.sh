#!/usr/bin/env bash
# The interface tests a pull request needs, from the files it changes (one per line on stdin): the test classes of
# the screens it changes, "all" for a change every screen depends on, nothing when it changes no screen. The run on
# master, after the merge, runs them all.
set -eu

tests=()
while IFS= read -r file; do
  case "$file" in
    # No screen of the iPhone: their own checks run anyway (HalkoCore's tests, the watch app's tests, the icons).
    *.md | docs/* | LICENSE | NOTICE | .gitignore | .gitattributes | AppIcon.icon/* | HalkoWatch/* | HalkoWatchUITests/* | Packages/HalkoCore/*) ;;
    # The link with the watch.
    Halko/Watch/*) ;;
    # The texts: the screens showing a new one are changed with it.
    Halko/Localizable.xcstrings) ;;
    HalkoUITests/TestSupport.swift)
      echo all
      exit
      ;;
    HalkoUITests/*Tests.swift)
      # Not a test removed.
      if [ -f "$file" ]; then
        name=${file##*/}
        tests+=("${name%.swift}")
      fi
      ;;
    # Opened from the workout editor only.
    Halko/Exercises/ExercisePicker.swift) tests+=(WorkoutEditorTests) ;;
    Halko/Exercises/AddToWorkout.swift) tests+=(AddToWorkoutTests) ;;
    Halko/Exercises/ExerciseEditor.swift) tests+=(ExerciseEditorTests) ;;
    # The list and the page of an exercise, which the editor and « Add to a workout » open from; in two columns on the
    # iPhone Duo open.
    Halko/Exercises/*) tests+=(ExercisesTests ExerciseEditorTests AddToWorkoutTests DuoTests) ;;
    # The workout editor, which « Add to a workout » opens too.
    Halko/Workouts/WorkoutEditor.swift | Halko/Workouts/ItemEditor.swift | Halko/Workouts/DurationPicker.swift)
      tests+=(WorkoutEditorTests AddToWorkoutTests)
      ;;
    # Its boxes and the swipe to delete a set, which the session uses too.
    Halko/Workouts/ValueField.swift) tests+=(WorkoutEditorTests AddToWorkoutTests LiveSessionTests) ;;
    # The tab and the page of a workout, which the editor and the session open from.
    Halko/Workouts/*) tests+=(WorkoutsTests FoldersTests WorkoutEditorTests LiveSessionTests DuoTests) ;;
    Halko/History/*) tests+=(HistoryTests DuoTests) ;;
    Halko/Tools/*) tests+=(ToolsTests DuoTests) ;;
    # What the end of a session and the history show alike.
    Halko/Session/SessionFigures.swift) tests+=(LiveSessionTests HistoryTests) ;;
    # The session, in two columns on the iPhone Duo open too.
    Halko/Session/*) tests+=(LiveSessionTests DuoTests) ;;
    # The settings, in two columns on the iPhone Duo open too, and what the session reads of them.
    Halko/Settings/*) tests+=(SettingsTests LiveSessionTests DuoTests) ;;
    # What the session shows outside the app.
    Halko/Health/* | Shared/*) tests+=(LiveSessionTests DynamicIslandTests) ;;
    # The Live Activity: the Dynamic Island, seen from the Home Screen.
    HalkoWidgets/*) tests+=(DynamicIslandTests) ;;
    # Anything else (the views shared by the screens, the colours, the sample data, the project, the CI): all.
    *)
      echo all
      exit
      ;;
  esac
done

if [ ${#tests[@]} -gt 0 ]; then
  printf '%s\n' "${tests[@]}" | sort -u
fi
