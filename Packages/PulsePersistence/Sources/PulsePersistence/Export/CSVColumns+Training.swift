import Foundation
import PulseDomain

/// Columns of the training tables, in the declaration order of the entities.
enum CSVColumns {
    static let profile: [CSVColumn<UserProfile>] = [
        .init(name: "id") { $1.uuid($0.id) }, .init(name: "first_name") { item, _ in item.firstName },
        .init(name: "sex") { $1.raw($0.sex) },
        .init(name: "birth_date") { $1.date($0.birthDate) }, .init(name: "height_cm") { $1.num($0.heightCm) },
        .init(name: "weight_kg") { $1.num($0.weightKg) }, .init(name: "target_weight_kg") { $1.num($0.targetWeightKg) },
        .init(name: "strength_level") { $1.raw($0.strengthLevel) },
        .init(name: "running_level") { $1.raw($0.runningLevel) }, .init(name: "training_age") { $1.raw($0.trainingAge) },
        .init(name: "training_age_set_at") { $1.date($0.trainingAgeSetAt) }, .init(name: "focus") { $1.num($0.focus) },
        .init(name: "training_days_per_week") { $1.int($0.trainingDaysPerWeek) },
        .init(name: "rest_weekdays") { $1.list($0.restWeekdays) },
        .init(name: "equipment_access") { $1.raw($0.equipmentAccess) }, .init(name: "pain_areas") { $1.list($0.painAreas) },
        .init(name: "weight_unit") { $1.raw($0.weightUnit) }, .init(name: "adaptation_enabled") { $1.bool($0.adaptationEnabled) },
        .init(name: "anti_interference_rules_disabled") { $1.list($0.antiInterferenceRulesDisabled) },
        .init(name: "upper_increment_kg") { $1.num($0.upperIncrementKg) },
        .init(name: "lower_increment_kg") { $1.num($0.lowerIncrementKg) }, .init(name: "bar_weight_kg") { $1.num($0.barWeightKg) },
        .init(name: "women_bar_weight_kg") { $1.num($0.womenBarWeightKg) },
        .init(name: "ez_bar_weight_kg") { $1.num($0.ezBarWeightKg) }, .init(name: "trap_bar_weight_kg") { $1.num($0.trapBarWeightKg) },
        .init(name: "available_plates_kg") { $1.doubles($0.availablePlatesKg) },
        .init(name: "default_rest_seconds") { $1.int($0.defaultRestSeconds) },
        .init(name: "auto_warmup_enabled") { $1.bool($0.autoWarmupEnabled) }, .init(name: "theme") { $1.raw($0.theme) },
        .init(name: "appearance") { $1.raw($0.appearance) },
        .init(name: "morning_score_notification") { $1.bool($0.morningScoreNotification) },
        .init(name: "morning_score_deadline_minutes") { $1.int($0.morningScoreDeadlineMinutes) },
        .init(name: "supplement_reminders_enabled") { $1.bool($0.supplementRemindersEnabled) },
        .init(name: "rest_timer_notification_enabled") { $1.bool($0.restTimerNotificationEnabled) },
        .init(name: "sleep_goal_minutes") { $1.int($0.sleepGoalMinutes) },
        .init(name: "weekday_wake_minutes") { $1.int($0.weekdayWakeMinutes) },
        .init(name: "weekend_wake_minutes") { $1.int($0.weekendWakeMinutes) },
        .init(name: "bedtime_reminder_enabled") { $1.bool($0.bedtimeReminderEnabled) },
        .init(name: "bedtime_reminder_lead_minutes") { $1.int($0.bedtimeReminderLeadMinutes) },
        .init(name: "onboarding_completed_at") { $1.date($0.onboardingCompletedAt) },
        .init(name: "active_program_id") { $1.uuid($0.activeProgramID) },
        .init(name: "deload_week_started_at") { $1.date($0.deloadWeekStartedAt) },
        .init(name: "deload_declined_at") { $1.date($0.deloadDeclinedAt) },
        .init(name: "training_breaks") { $1.breaks($0.trainingBreaks) },
        .init(name: "created_at") { $1.date($0.createdAt) }, .init(name: "updated_at") { $1.date($0.updatedAt) }
    ]

    static let programs: [CSVColumn<Program>] = [
        .init(name: "id") { $1.uuid($0.id) }, .init(name: "name") { item, _ in item.name },
        .init(name: "template_id") { item, _ in item.templateID }, .init(name: "sessions_per_week") { $1.int($0.sessionsPerWeek) },
        .init(name: "week_layout") { $1.json($0.weekLayout) }, .init(name: "is_archived") { $1.bool($0.isArchived) },
        .init(name: "block_weeks") { $1.int($0.block?.weeks) }, .init(name: "block_start_day") { item, _ in item.block?.startDayKey },
        .init(name: "created_at") { $1.date($0.createdAt) }, .init(name: "updated_at") { $1.date($0.updatedAt) }
    ]

    static let routineDays: [CSVColumn<(UUID, RoutineDay)>] = [
        .init(name: "id") { $1.uuid($0.1.id) }, .init(name: "program_id") { $1.uuid($0.0) },
        .init(name: "order") { $1.int($0.1.order) }, .init(name: "name") { item, _ in item.1.name },
        .init(name: "kind") { $1.raw($0.1.kind) }, .init(name: "run_type") { $1.raw($0.1.runType) },
        .init(name: "run_target_minutes") { $1.int($0.1.runTargetMinutes) }, .init(name: "run_target_km") { $1.num($0.1.runTargetKm) },
        .init(name: "run_intervals") { item, format in item.1.runIntervals.flatMap { format.json($0) } }
    ]

    static let routineExercises: [CSVColumn<(UUID, RoutineExercise)>] = [
        .init(name: "id") { $1.uuid($0.1.id) }, .init(name: "routine_day_id") { $1.uuid($0.0) },
        .init(name: "order") { $1.int($0.1.order) }, .init(name: "content_exercise_id") { item, _ in item.1.exercise.contentID },
        .init(name: "user_exercise_id") { $1.uuid($0.1.exercise.userID) }, .init(name: "sets") { $1.int($0.1.sets) },
        .init(name: "reps_min") { $1.int($0.1.repsMin) }, .init(name: "reps_max") { $1.int($0.1.repsMax) },
        .init(name: "target_rpe") { $1.num($0.1.targetRPE) }, .init(name: "rest_seconds") { $1.int($0.1.restSeconds) },
        .init(name: "superset_group") { $1.int($0.1.supersetGroup) },
        .init(name: "set_targets") { $1.json($0.1.setTargets) }
    ]

    static let userExercises: [CSVColumn<UserExercise>] = [
        .init(name: "id") { $1.uuid($0.id) }, .init(name: "name") { item, _ in item.name },
        .init(name: "primary_muscle") { $1.raw($0.primaryMuscle) }, .init(name: "secondary_muscles") { $1.list($0.secondaryMuscles) },
        .init(name: "equipment") { $1.raw($0.equipment) }, .init(name: "pattern") { $1.raw($0.pattern) },
        .init(name: "region") { $1.raw($0.region) }, .init(name: "is_unilateral") { $1.bool($0.isUnilateral) },
        .init(name: "default_increment_kg") { $1.num($0.defaultIncrementKg) },
        .init(name: "default_rest_seconds") { $1.int($0.defaultRestSeconds) }, .init(name: "load_kind") { $1.raw($0.loadKind) },
        .init(name: "is_compound") { $1.bool($0.isCompound) }, .init(name: "tracks_duration") { $1.bool($0.tracksDuration) },
        .init(name: "is_archived") { $1.bool($0.isArchived) },
        .init(name: "created_at") { $1.date($0.createdAt) }, .init(name: "updated_at") { $1.date($0.updatedAt) }
    ]

    static let exerciseSettings: [CSVColumn<ExerciseSettings>] = [
        .init(name: "id") { $1.uuid($0.id) }, .init(name: "content_exercise_id") { item, _ in item.exercise.contentID },
        .init(name: "user_exercise_id") { $1.uuid($0.exercise.userID) }, .init(name: "increment_kg") { $1.num($0.incrementKg) },
        .init(name: "warmup_set_count") { $1.int($0.warmupSetCount) }, .init(name: "bar_type") { $1.raw($0.barType) },
        .init(name: "rpe_enabled") { $1.bool($0.rpeEnabled) }, .init(name: "progression_enabled") { $1.bool($0.progressionEnabled) },
        .init(name: "goal_weight_kg") { $1.num($0.longTermGoal?.weightKg) }, .init(name: "goal_reps") { $1.int($0.longTermGoal?.reps) },
        .init(name: "goal_set_at") { $1.date($0.longTermGoal?.setAt) }, .init(name: "is_favorite") { $1.bool($0.isFavorite) },
        .init(name: "created_at") { $1.date($0.createdAt) }, .init(name: "updated_at") { $1.date($0.updatedAt) }
    ]

    static let workoutSessions: [CSVColumn<WorkoutSession>] = [
        .init(name: "id") { $1.uuid($0.id) }, .init(name: "started_at") { $1.date($0.startedAt) },
        .init(name: "ended_at") { $1.date($0.endedAt) }, .init(name: "kind") { $1.raw($0.kind) },
        .init(name: "source") { $1.raw($0.source) }, .init(name: "status") { $1.raw($0.status) },
        .init(name: "program_id") { $1.uuid($0.programID) }, .init(name: "routine_day_id") { $1.uuid($0.routineDayID) },
        .init(name: "title") { item, _ in item.title }, .init(name: "applied_adjustments") { $1.json($0.appliedAdjustments) },
        .init(name: "refused_adjustments") { $1.json($0.refusedAdjustments) }, .init(name: "overall_rpe") { $1.num($0.overallRPE) },
        .init(name: "note") { item, _ in item.note }, .init(name: "tonnage_kg") { $1.num($0.tonnageKg) },
        .init(name: "duration_minutes") { $1.num($0.durationMinutes) }, .init(name: "distance_meters") { $1.num($0.distanceMeters) },
        .init(name: "average_heart_rate") { $1.num($0.averageHeartRate) }, .init(name: "estimated_rpe") { $1.num($0.estimatedRPE) },
        .init(name: "health_kit_uuid") { item, _ in item.healthKitUUID },
        .init(name: "exercise_notes") { $1.json($0.exerciseNotes) }, .init(name: "activity_type") { $1.raw($0.activityType) },
        .init(name: "created_at") { $1.date($0.createdAt) }, .init(name: "updated_at") { $1.date($0.updatedAt) }
    ]

    static let workoutSets: [CSVColumn<(UUID, WorkoutSet)>] = [
        .init(name: "id") { $1.uuid($0.1.id) }, .init(name: "session_id") { $1.uuid($0.0) },
        .init(name: "order") { $1.int($0.1.order) }, .init(name: "content_exercise_id") { item, _ in item.1.exercise.contentID },
        .init(name: "user_exercise_id") { $1.uuid($0.1.exercise.userID) }, .init(name: "exercise_name") { item, _ in item.1.exerciseName },
        .init(name: "set_type") { $1.raw($0.1.setType) }, .init(name: "superset_group") { $1.int($0.1.supersetGroup) },
        .init(name: "planned_weight_kg") { $1.num($0.1.plannedWeightKg) }, .init(name: "planned_reps") { $1.int($0.1.plannedReps) },
        .init(name: "actual_weight_kg") { $1.num($0.1.actualWeightKg) }, .init(name: "actual_reps") { $1.int($0.1.actualReps) },
        .init(name: "rpe") { $1.num($0.1.rpe) }, .init(name: "rest_seconds") { $1.int($0.1.restSeconds) },
        .init(name: "completed_at") { $1.date($0.1.completedAt) }, .init(name: "is_personal_record") { $1.bool($0.1.isPersonalRecord) },
        .init(name: "replaced_content_exercise_id") { item, _ in item.1.replacedExercise?.contentID },
        .init(name: "replaced_user_exercise_id") { $1.uuid($0.1.replacedExercise?.userID) },
        .init(name: "replacement_reason") { $1.raw($0.1.replacementReason) },
        .init(name: "duration_seconds") { $1.int($0.1.durationSeconds) },
        .init(name: "distance_meters") { $1.num($0.1.distanceMeters) }
    ]

    /// The track itself is not flattened: only its point count, the times per km, the elevation gain and, for a guided intervals
    /// workout, the rank, time and distance of each effort appear. A missing distance stays an empty cell between two
    /// `|`, so that each value keeps the rank of its effort.
    static let runTracks: [CSVColumn<RunTrack>] = [
        .init(name: "session_id") { $1.uuid($0.id) },
        .init(name: "split_seconds") { $1.doubles($0.splits.map(\.seconds)) },
        .init(name: "elevation_gain_meters") { $1.num($0.elevationGainMeters) },
        .init(name: "interval_effort_repetitions") { $1.doubles($0.intervalEfforts.map { Double($0.repetition) }) },
        .init(name: "interval_effort_seconds") { $1.doubles($0.intervalEfforts.map(\.seconds)) },
        .init(name: "interval_effort_meters") { $1.doubles($0.intervalEfforts.map(\.distanceMeters)) },
        .init(name: "point_count") { $1.int($0.points.count) }
    ]

    /// The bytes are not in the table: `file` is the relative path of the `.jpg` actually written in the archive (`files`),
    /// or, without an archive, the name the export would give in its time zone, like the dates of the other columns.
    static func sessionPhotos(timeZone: TimeZone, files: [UUID: String]) -> [CSVColumn<SessionPhoto>] {
        [
            .init(name: "id") { $1.uuid($0.id) }, .init(name: "session_id") { $1.uuid($0.sessionID) },
            .init(name: "order") { $1.int($0.order) }, .init(name: "created_at") { $1.date($0.createdAt) },
            .init(name: "file") { photo, _ in files[photo.id] ?? ExportNaming.photoPath(photo, timeZone: timeZone) }
        ]
    }
}
