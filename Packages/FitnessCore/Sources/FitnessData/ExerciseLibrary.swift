import Foundation
import FitnessContracts

public struct ExerciseLibrary: ExerciseLibraryProviding, Sendable {
    public let allExercises: [ExerciseItem]

    public init() {
        self.allExercises = Self.defaultExercises
    }

    public func eligibleExercises(excluding limits: Set<MovementLimit>) -> [ExerciseItem] {
        guard !limits.contains(.otherOrUnsure) else {
            return []
        }
        return allExercises.filter { $0.excludedBy.isDisjoint(with: limits) }
    }

    private static let aceLibraryURL = URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/")!
    private static let aceKettlebellURL = URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/kettlebells/")!
    private static let aceBandURL = URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/resistance-bands-cables/")!
    private static let aceBallURL = URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/stability-ball/")!

    private static let defaultExercises: [ExerciseItem] = [
        // MARK: - Strength (None / Bodyweight)
        ExerciseItem(
            id: "bodyweightSquat",
            name: "Bodyweight Squat",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/135/bodyweight-squat/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Stand feet shoulder-width, sit hips back, keep chest tall, stand smoothly.",
            steps: [
                "Stand with feet about shoulder-width apart and toes pointed slightly out.",
                "Keep your chest lifted and sit your hips back and down as if reaching for a chair.",
                "Stop at a comfortable depth with heels flat on the floor.",
                "Press through your whole foot to stand back up smoothly."
            ],
            safetyNote: "Stop immediately if you feel sharp knee, hip, or back pain. Keep knees tracking over toes.",
            isTimedHold: false,
            excludedBy: [.knee],
            exclusionReason: "Minimizes deep knee flexion and kneeling compression."
        ),
        ExerciseItem(
            id: "gluteBridge",
            name: "Glute Bridge",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/49/glute-bridge/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Lie back with knees bent, squeeze glutes to lift hips, lower with control.",
            steps: [
                "Lie on your back with knees bent, feet flat on the floor hip-width apart, arms by your sides.",
                "Brace your core gently and press through your heels to lift your hips.",
                "Pause briefly when hips align with knees and shoulders without arching your lower back.",
                "Lower your hips slowly back to the floor."
            ],
            safetyNote: "Avoid pushing into lower-back arch at the top; stop if you feel cramping or sharp pain.",
            isTimedHold: false,
            excludedBy: [],
            exclusionReason: nil
        ),
        ExerciseItem(
            id: "bentKneePushUp",
            name: "Bent-Knee Push-Up",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/13/bent-knee-push-up/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Knees down, straight line head to knees, lower chest slowly, press up.",
            steps: [
                "Start on hands and knees with hands slightly wider than shoulders.",
                "Walk knees back slightly until your head, torso, and thighs form a straight line.",
                "Bend elbows at a comfortable angle to lower your chest toward the floor.",
                "Press steadily through your palms to return to the start."
            ],
            safetyNote: "Use a folded towel under knees if needed; stop if shoulders, wrists, or elbows hurt.",
            isTimedHold: false,
            excludedBy: [.knee, .shoulder],
            exclusionReason: "Avoids kneeling compression on the knee and loaded pressing on the shoulder."
        ),
        ExerciseItem(
            id: "supermans",
            name: "Supermans",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/9/supermans/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Lie face down, lift arms and legs gently a few inches, hold briefly, lower.",
            steps: [
                "Lie face down on a mat with arms extended forward and legs straight behind you.",
                "Look down at the floor to keep your neck neutral.",
                "Gently lift your chest, arms, and legs a few inches off the floor.",
                "Pause for a slow breath, then lower back down with control."
            ],
            safetyNote: "Keep the lift small and comfortable; stop if you feel pinching in your lower back or shoulders.",
            isTimedHold: false,
            excludedBy: [.lowerBack, .shoulder],
            exclusionReason: "Avoids spinal extension loading on the lower back and overhead reach on the shoulder."
        ),
        ExerciseItem(
            id: "crunch",
            name: "Crunch",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/52/crunch/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Lie back with knees bent, curl shoulders up gently, exhale, lower slowly.",
            steps: [
                "Lie on your back with knees bent and feet flat on the floor.",
                "Cross arms over your chest or place fingertips lightly behind your ears.",
                "Exhale as you curl your shoulder blades slightly off the floor without pulling your neck.",
                "Inhale and lower your upper back slowly to the mat."
            ],
            safetyNote: "Do not yank on your neck; stop if your neck or lower back feels strained.",
            isTimedHold: false,
            excludedBy: [.lowerBack],
            exclusionReason: "Avoids spinal flexion loading on the lower back."
        ),
        ExerciseItem(
            id: "sidePlankModified",
            name: "Side Plank - modified",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/100/side-plank-modified/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Bottom knee bent, elbow under shoulder, lift hips steady, breathe calmly.",
            steps: [
                "Lie on one side with your bottom elbow directly under your shoulder and knees bent.",
                "Stack your top leg over your bottom leg and keep your head aligned with your spine.",
                "Exhale, brace your core, and lift your hips off the mat while keeping your bottom knee down.",
                "Hold steadily for the timed duration while breathing calmly, then switch sides."
            ],
            // Hold durations are UNREVIEWED until checked by a qualified trainer.
            safetyNote: "Timed hold per side. Stop if shoulder or knee feels sharp pressure.",
            isTimedHold: true,
            defaultDurationSeconds: 20,
            excludedBy: [.knee, .shoulder],
            exclusionReason: "Avoids kneeling pressure on the knee and weight-bearing on the shoulder."
        ),
        ExerciseItem(
            id: "standingCalfRaisesWall",
            name: "Standing Calf Raises - Wall",
            sourceURL: URL(string: "https://www.acefitness.org/resources/everyone/exercise-library/73/standing-calf-raises-wall/")!,
            category: .strength,
            equipment: .none,
            shortCue: "Hands on wall, rise onto balls of feet, pause, lower heels slowly.",
            steps: [
                "Stand facing a wall with palms resting lightly on it for balance.",
                "Place feet hip-width apart with knees straight but not locked.",
                "Rise steadily onto the balls of both feet and pause briefly at the top.",
                "Lower your heels slowly back to the floor with control."
            ],
            safetyNote: "Use the wall only for balance; stop if you feel calf cramping or Achilles pain.",
            isTimedHold: false,
            excludedBy: [],
            exclusionReason: nil
        ),

        // MARK: - Strength (Dumbbells)
        ExerciseItem(
            id: "dumbbellGobletSquat",
            name: "Goblet Squat",
            sourceURL: aceLibraryURL,
            category: .strength,
            equipment: .dumbbells,
            shortCue: "Hold one dumbbell at chest, sit hips back, keep elbows tucked, stand smoothly.",
            steps: [
                "Stand with feet slightly wider than hip-width, holding one dumbbell vertically at your chest.",
                "Tuck your elbows close to your ribs and brace your core.",
                "Sit your hips back and down until thighs are comfortable, keeping heels flat.",
                "Press through your feet to stand back up tall."
            ],
            safetyNote: "Choose a light weight you can control; stop if knees or lower back hurt.",
            isTimedHold: false,
            excludedBy: [.knee],
            exclusionReason: "Minimizes deep knee flexion under added load."
        ),
        ExerciseItem(
            id: "dumbbellRow",
            name: "Dumbbell Row",
            sourceURL: aceLibraryURL,
            category: .strength,
            equipment: .dumbbells,
            shortCue: "Hinge gently at hips, flat back, pull dumbbells toward ribs, lower slowly.",
            steps: [
                "Stand with feet hip-width apart holding light dumbbells by your sides.",
                "Hinge forward slightly at the hips with knees soft and spine neutral.",
                "Draw shoulder blades back and pull the dumbbells toward your lower ribs.",
                "Lower the weights slowly with control without rounding your back."
            ],
            safetyNote: "Keep your neck long and lower back neutral; reduce weight if your back fatigues.",
            isTimedHold: false,
            excludedBy: [.lowerBack],
            exclusionReason: "Avoids sustained hip-hinge loading on a sensitive lower back."
        ),
        ExerciseItem(
            id: "dumbbellOverheadPress",
            name: "Dumbbell Overhead Press",
            sourceURL: aceLibraryURL,
            category: .strength,
            equipment: .dumbbells,
            shortCue: "Dumbbells at shoulders, brace core, press straight up, lower with control.",
            steps: [
                "Stand or sit tall with dumbbells resting lightly at shoulder height, palms facing forward.",
                "Brace your core so your lower back stays neutral without arching.",
                "Press the dumbbells steadily overhead until arms are nearly straight.",
                "Lower them slowly back to shoulder height."
            ],
            safetyNote: "Do not arch your lower back; stop if you feel pinching in either shoulder.",
            isTimedHold: false,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids overhead pressing on a painful shoulder."
        ),
        ExerciseItem(
            id: "dumbbellBicepsCurl",
            name: "Dumbbell Biceps Curl",
            sourceURL: aceLibraryURL,
            category: .strength,
            equipment: .dumbbells,
            shortCue: "Elbows by sides, curl dumbbells smoothly toward shoulders, lower slowly.",
            steps: [
                "Stand tall with feet hip-width apart, holding dumbbells at your sides with palms forward.",
                "Keep your upper arms steady beside your ribs.",
                "Bend your elbows to curl the dumbbells smoothly toward your shoulders.",
                "Lower slowly back to the start without swinging your torso."
            ],
            safetyNote: "Use a light weight so your shoulders stay relaxed and still.",
            isTimedHold: false,
            excludedBy: [],
            exclusionReason: nil
        ),

        // MARK: - Strength (Resistance Band)
        ExerciseItem(
            id: "resistanceBandHighRow",
            name: "Resistance Band High Row",
            sourceURL: aceBandURL,
            category: .strength,
            equipment: .resistanceBand,
            shortCue: "Anchor band ahead, pull handles toward upper chest, squeeze shoulder blades.",
            steps: [
                "Loop or anchor the band securely at chest height and hold both ends with arms extended.",
                "Step back gently until there is light tension, standing tall with knees soft.",
                "Pull the band toward your upper chest while keeping elbows lifted and shoulders down.",
                "Return your arms forward slowly with control."
            ],
            safetyNote: "Check that the band is anchored securely before pulling; stop if shoulders pinch.",
            isTimedHold: false,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids high-elbow rowing stress on a sensitive shoulder."
        ),
        ExerciseItem(
            id: "resistanceBandChestPress",
            name: "Resistance Band Chest Press",
            sourceURL: aceBandURL,
            category: .strength,
            equipment: .resistanceBand,
            shortCue: "Band behind upper back, press handles forward smoothly, return with control.",
            steps: [
                "Wrap the band behind your upper back and hold the handles near chest level.",
                "Stagger your stance slightly for balance and brace your core.",
                "Press both hands forward until arms are extended without locking elbows.",
                "Bend elbows slowly to return to the start."
            ],
            safetyNote: "Keep wrists neutral and shoulders away from your ears.",
            isTimedHold: false,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids horizontal pressing load on a painful shoulder."
        ),
        ExerciseItem(
            id: "resistanceBandBicepsCurl",
            name: "Resistance Band Biceps Curl",
            sourceURL: aceBandURL,
            category: .strength,
            equipment: .resistanceBand,
            shortCue: "Stand on band center, elbows tucked, curl handles up, lower slowly.",
            steps: [
                "Stand on the center of the resistance band with feet hip-width apart.",
                "Hold the handles with palms facing forward and elbows tucked by your sides.",
                "Curl your hands smoothly toward your shoulders against band tension.",
                "Lower slowly while keeping tension controlled."
            ],
            safetyNote: "Keep the band flat under your arches so it cannot slip.",
            isTimedHold: false,
            excludedBy: [],
            exclusionReason: nil
        ),
        ExerciseItem(
            id: "resistanceBandReverseLunge",
            name: "Resistance Band Anti-Rotation Reverse Lunge",
            sourceURL: aceBandURL,
            category: .strength,
            equipment: .resistanceBand,
            shortCue: "Hold band at chest, step one foot back into shallow lunge, return steady.",
            steps: [
                "Anchor the band at chest height to one side and hold the handle at your sternum.",
                "Stand tall facing forward so the band pulls gently sideways.",
                "Step one foot back into a comfortable shallow lunge while keeping your torso square.",
                "Press through your front foot to return to standing."
            ],
            safetyNote: "Keep the lunge shallow and controlled; stop if your front knee feels strained.",
            isTimedHold: false,
            excludedBy: [.knee],
            exclusionReason: "Avoids single-leg knee flexion under load."
        ),

        // MARK: - Strength (Stability Ball)
        ExerciseItem(
            id: "stabilityBallCrunch",
            name: "Stability Ball Crunch",
            sourceURL: aceBallURL,
            category: .strength,
            equipment: .stabilityBall,
            shortCue: "Mid-back supported on ball, feet flat, curl shoulders gently, lower slowly.",
            steps: [
                "Sit on the stability ball and walk feet forward until your mid-back rests comfortably on top.",
                "Keep feet hip-width apart and flat on the floor for steady balance.",
                "Cross arms over your chest and curl your upper back gently upward.",
                "Lower slowly back onto the ball without over-arching."
            ],
            safetyNote: "Move slowly so the ball stays steady; stop if your lower back feels strained.",
            isTimedHold: false,
            excludedBy: [.lowerBack],
            exclusionReason: "Avoids spinal flexion on an unstable surface for lower-back limits."
        ),
        ExerciseItem(
            id: "stabilityBallGluteBridge",
            name: "Stability Ball Glute Bridge",
            sourceURL: aceBallURL,
            category: .strength,
            equipment: .stabilityBall,
            shortCue: "Lie back, calves or feet on ball, squeeze glutes to lift hips, lower slowly.",
            steps: [
                "Lie on your back with arms wide on the floor and heels resting on top of the stability ball.",
                "Brace your core gently and press your heels into the ball to lift your hips.",
                "Hold briefly when your body forms a straight line from shoulders to ankles.",
                "Lower your hips smoothly back to the mat."
            ],
            safetyNote: "Keep the ball close enough to avoid hamstring cramping; stop if lower back arches.",
            isTimedHold: false,
            excludedBy: [],
            exclusionReason: nil
        ),
        ExerciseItem(
            id: "stabilityBallPushUp",
            name: "Stability Ball Push-Up",
            sourceURL: aceBallURL,
            category: .strength,
            equipment: .stabilityBall,
            shortCue: "Hands wide on steady ball against wall or floor, lower chest, press up.",
            steps: [
                "Place the stability ball against a wall at chest height or steady on a mat.",
                "Place both hands firmly on the sides of the ball with your body in a straight line.",
                "Bend elbows slowly to lower your chest toward the ball.",
                "Press smoothly back to the start without shrugging your shoulders."
            ],
            safetyNote: "Start against a wall if you are new to the ball; stop if wrists or shoulders hurt.",
            isTimedHold: false,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids unstable pressing load on a sensitive shoulder."
        ),
        ExerciseItem(
            id: "stabilityBallPlankRollOut",
            name: "Stability Ball Kneeling Plank Roll-Out",
            sourceURL: aceBallURL,
            category: .strength,
            equipment: .stabilityBall,
            shortCue: "Knees on mat, forearms on ball, roll slightly forward, brace core, pull back.",
            steps: [
                "Kneel on a padded mat with your forearms resting on top of the stability ball.",
                "Brace your core and keep a straight line from head to knees.",
                "Roll the ball forward a few inches while keeping your lower back flat.",
                "Draw your forearms back toward your knees with control."
            ],
            safetyNote: "Keep the roll small so your lower back never sags; pad your knees.",
            isTimedHold: false,
            excludedBy: [.knee, .lowerBack, .shoulder],
            exclusionReason: "Avoids kneeling pressure, spinal extension load, and shoulder weight-bearing."
        ),

        // MARK: - Strength (Kettlebell)
        ExerciseItem(
            id: "kettlebellCleanAndPress",
            name: "Kettlebell Clean and Press",
            sourceURL: aceKettlebellURL,
            category: .strength,
            equipment: .kettlebell,
            shortCue: "Rack kettlebell at shoulder with soft wrist, press overhead, lower smoothly.",
            steps: [
                "Stand feet shoulder-width apart and bring a light kettlebell cleanly to shoulder rack position.",
                "Keep your forearm vertical and wrist straight against your chest.",
                "Brace your core and press the kettlebell overhead until your arm is aligned with your ear.",
                "Lower back to rack position slowly before setting it down safely."
            ],
            safetyNote: "Start with a light kettlebell; stop if your shoulder or lower back feels strained.",
            isTimedHold: false,
            excludedBy: [.shoulder, .lowerBack],
            exclusionReason: "Avoids overhead pressing and ballistic hip-hinge loading."
        ),
        ExerciseItem(
            id: "kettlebellGobletSquat",
            name: "Kettlebell Goblet Squat",
            sourceURL: aceKettlebellURL,
            category: .strength,
            equipment: .kettlebell,
            shortCue: "Hold kettlebell horns at chest, sit hips back, keep chest tall, stand up.",
            steps: [
                "Hold a kettlebell by its side horns close to your chest with elbows tucked.",
                "Stand with feet slightly wider than hip-width and heels grounded.",
                "Lower your hips back and down to a comfortable squat depth.",
                "Drive through your whole foot to stand back up tall."
            ],
            safetyNote: "Stop immediately if you feel sharp knee or lower-back pain.",
            isTimedHold: false,
            excludedBy: [.knee],
            exclusionReason: "Minimizes deep knee flexion under added weight."
        ),

        // MARK: - Stretching (Countdown Timer)
        ExerciseItem(
            id: "standingChestStretch",
            name: "Standing Chest Stretch",
            sourceURL: aceLibraryURL,
            category: .stretching,
            equipment: .none,
            shortCue: "Stand tall, draw shoulders back and down, open chest gently, breathe steadily.",
            steps: [
                "Stand with feet hip-width apart and knees soft.",
                "Roll your shoulders back and down, reaching hands gently behind your hips.",
                "Lift your chest slightly until you feel a mild, comfortable stretch across the front of your chest.",
                "Hold calmly for the timer while breathing deeply."
            ],
            safetyNote: "Stretch to mild tension only, never sharp shoulder pain.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids end-range anterior shoulder stretch on a painful shoulder."
        ),
        ExerciseItem(
            id: "overheadTricepsStretch",
            name: "Overhead Triceps Stretch",
            sourceURL: aceLibraryURL,
            category: .stretching,
            equipment: .none,
            shortCue: "Reach one arm up, bend elbow behind head, support gently, breathe calmly.",
            steps: [
                "Stand or sit tall with shoulders relaxed away from your ears.",
                "Reach one arm overhead and bend your elbow so your hand rests toward your upper back.",
                "Use your opposite hand to apply light, comfortable pressure above the bent elbow.",
                "Hold for the timer, then repeat gently on the other side."
            ],
            safetyNote: "Keep your chin level and avoid forcing the shoulder joint.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids overhead shoulder elevation when shoulder is limited."
        ),
        ExerciseItem(
            id: "kneelingHipFlexorStretch",
            name: "Kneeling Hip-Flexor Stretch",
            sourceURL: aceLibraryURL,
            category: .stretching,
            equipment: .none,
            shortCue: "One knee on padded mat, tall torso, shift hips forward slightly, breathe.",
            steps: [
                "Kneel on a padded mat on one knee with the opposite foot flat in front of you.",
                "Keep your torso upright and gently tuck your pelvis.",
                "Shift your hips forward slightly until you feel a mild stretch in the front of the back hip.",
                "Hold steadily for the timer, then switch sides."
            ],
            safetyNote: "Use a folded towel under your back knee; stop if knee or lower back pinches.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.knee],
            exclusionReason: "Avoids direct kneeling pressure on a sensitive knee."
        ),
        ExerciseItem(
            id: "seatedButterflyStretch",
            name: "Seated Butterfly Stretch",
            sourceURL: aceLibraryURL,
            category: .stretching,
            equipment: .none,
            shortCue: "Sit tall with soles of feet together, let knees relax outward, breathe slowly.",
            steps: [
                "Sit on a mat with your spine tall and bring the soles of your feet together.",
                "Hold your ankles or shins lightly without pulling your back rounded.",
                "Let your knees relax gently toward the floor until you feel a mild inner-thigh stretch.",
                "Hold calmly for the timer."
            ],
            safetyNote: "Never bounce your knees; sit on a folded towel if your hips feel tight.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.knee],
            exclusionReason: "Avoids deep bent-knee external rotation if knee is painful."
        ),
        ExerciseItem(
            id: "seatedBentKneeBicepsStretch",
            name: "Seated Bent-Knee Biceps Stretch",
            sourceURL: aceLibraryURL,
            category: .stretching,
            equipment: .none,
            shortCue: "Sit knees bent, hands behind hips fingers back, slide hips slightly forward.",
            steps: [
                "Sit on a mat with knees bent and feet flat on the floor.",
                "Place your hands on the floor behind you with fingers pointing away from your body.",
                "Keep your chest lifted and gently slide your hips forward an inch or two.",
                "Hold at a mild stretch across your arms and chest for the timer."
            ],
            safetyNote: "Keep elbows slightly soft and stop if wrists or shoulders feel pinched.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.shoulder],
            exclusionReason: "Avoids shoulder extension stretch on a painful shoulder."
        ),
        ExerciseItem(
            id: "ninetyLatStretch",
            name: "90 Lat Stretch",
            sourceURL: aceLibraryURL,
            category: .stretching,
            equipment: .none,
            shortCue: "Hands on wall or chair back, hinge hips back, lengthen sides, breathe deeply.",
            steps: [
                "Stand facing a wall or sturdy chair back and place both hands on it at hip height.",
                "Walk your feet back and hinge gently at the hips with knees soft.",
                "Let your chest drop slightly toward the floor to lengthen your upper back and sides.",
                "Hold steadily for the timer while breathing calmly."
            ],
            safetyNote: "Keep knees slightly bent so your lower back stays comfortable.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.shoulder, .lowerBack],
            exclusionReason: "Avoids overhead reach and sustained hip-hinge hold."
        ),

        // MARK: - Yoga (Countdown Timer)
        ExerciseItem(
            id: "catCow",
            name: "Cat-Cow",
            sourceURL: aceLibraryURL,
            category: .yoga,
            equipment: .none,
            shortCue: "Hands and knees, alternate gentle arch and round with slow breaths.",
            steps: [
                "Start on hands and knees with wrists under shoulders and knees under hips.",
                "Inhale as you gently soften your belly toward the mat and lift your gaze slightly.",
                "Exhale as you round your spine smoothly toward the ceiling and tuck your chin.",
                "Flow slowly between both shapes for the timer."
            ],
            safetyNote: "Keep movements small and pain-free; pad knees or wrists if needed.",
            isTimedHold: true,
            defaultDurationSeconds: 45,
            excludedBy: [.knee, .lowerBack],
            exclusionReason: "Avoids kneeling pressure and repeated spinal flexion/extension."
        ),
        ExerciseItem(
            id: "childsPose",
            name: "Child's Pose",
            sourceURL: aceLibraryURL,
            category: .yoga,
            equipment: .none,
            shortCue: "Knees comfortable, sit hips back toward heels, reach arms forward, rest.",
            steps: [
                "Kneel on a mat with big toes touching and knees comfortably apart.",
                "Sit your hips back toward your heels and fold your torso forward.",
                "Rest your forehead toward the mat with arms extended or stacked under your brow.",
                "Breathe slowly into your back ribs for the timer."
            ],
            safetyNote: "Place a pillow behind your knees or under your forehead for comfort.",
            isTimedHold: true,
            defaultDurationSeconds: 45,
            excludedBy: [.knee],
            exclusionReason: "Avoids deep knee flexion and kneeling compression."
        ),
        ExerciseItem(
            id: "cobraExercise",
            name: "Cobra",
            sourceURL: aceLibraryURL,
            category: .yoga,
            equipment: .none,
            shortCue: "Lie face down, hands under shoulders, lift chest gently, keep elbows soft.",
            steps: [
                "Lie face down with legs extended and hands resting lightly beside your ribs.",
                "Press the tops of your feet into the mat and draw shoulders away from your ears.",
                "Inhale and lift your chest gently a few inches using your upper back.",
                "Hold calmly for the timer while breathing smoothly."
            ],
            safetyNote: "Keep the lift low and comfortable; stop if you feel lower-back pinching.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.lowerBack, .shoulder],
            exclusionReason: "Avoids prone spinal extension and shoulder pressing."
        ),
        ExerciseItem(
            id: "downwardFacingDog",
            name: "Downward-Facing Dog",
            sourceURL: aceLibraryURL,
            category: .yoga,
            equipment: .none,
            shortCue: "Hands shoulder-width, lift hips up and back, knees soft, lengthen spine.",
            steps: [
                "Start on hands and knees with fingers spread wide.",
                "Tuck your toes and press through your palms to lift your hips up and back.",
                "Keep a generous bend in your knees so your spine stays long.",
                "Hold calmly and breathe evenly for the timer."
            ],
            safetyNote: "Bend knees as much as needed; stop if wrists or shoulders hurt.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.shoulder, .lowerBack],
            exclusionReason: "Avoids inverted shoulder weight-bearing and hamstring/back tension."
        ),
        ExerciseItem(
            id: "warriorOne",
            name: "Warrior I",
            sourceURL: aceLibraryURL,
            category: .yoga,
            equipment: .none,
            shortCue: "Step one foot back, bend front knee gently, reach arms up, stand steady.",
            steps: [
                "Stand tall and step one foot back about three feet with the back heel grounded.",
                "Bend your front knee slightly over your ankle while squaring hips forward.",
                "Reach your arms overhead with shoulders relaxed, or keep hands at your hips.",
                "Hold steady for the timer, then switch sides."
            ],
            safetyNote: "Keep your stance comfortable and back heel grounded; stop if knee hurts.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.knee, .shoulder],
            exclusionReason: "Avoids sustained bent-knee lunge and overhead arm reach."
        ),
        ExerciseItem(
            id: "warriorTwo",
            name: "Warrior II",
            sourceURL: aceLibraryURL,
            category: .yoga,
            equipment: .none,
            shortCue: "Wide stance, front knee bent over ankle, arms wide at shoulder height.",
            steps: [
                "Take a comfortable wide stance with your front toes pointing forward and back foot angled.",
                "Bend your front knee gently so it tracks over your second toe.",
                "Extend your arms out to shoulder height with palms down and gaze over your front hand.",
                "Hold steadily for the timer, then switch sides."
            ],
            safetyNote: "Shorten your stance if your knee or groin feels strained.",
            isTimedHold: true,
            defaultDurationSeconds: 30,
            excludedBy: [.knee],
            exclusionReason: "Avoids sustained bent-knee lunge load."
        ),

        // MARK: - Cardio
        ExerciseItem(
            id: "jumpingJacks",
            name: "Jumping Jacks",
            sourceURL: aceLibraryURL,
            category: .cardio,
            equipment: .none,
            shortCue: "Step or hop feet wide as arms sweep overhead, land softly, keep rhythm steady.",
            steps: [
                "Stand tall with feet together and arms resting at your sides.",
                "Jump or step feet out to shoulder-width while swinging arms smoothly overhead.",
                "Land softly on the balls of your feet with knees slightly bent.",
                "Return feet and arms to the start in a steady rhythm."
            ],
            safetyNote: "Step one foot out at a time for a low-impact option; stop if joints hurt.",
            isTimedHold: false,
            excludedBy: [.knee, .shoulder],
            exclusionReason: "Avoids repetitive impact on knees and overhead arm swings."
        ),
        ExerciseItem(
            id: "mountainClimbers",
            name: "Mountain Climbers",
            sourceURL: aceLibraryURL,
            category: .cardio,
            equipment: .none,
            shortCue: "High plank or hands on bench, drive one knee forward at a time, hips level.",
            steps: [
                "Start in a high plank with hands under shoulders, or hands on a sturdy bench.",
                "Brace your core so your body forms a straight line from head to heels.",
                "Draw one knee smoothly toward your chest without letting hips bounce.",
                "Step that foot back and alternate legs at a controlled pace."
            ],
            safetyNote: "Elevate your hands on a counter or bench to reduce wrist and shoulder load.",
            isTimedHold: false,
            excludedBy: [.knee, .shoulder, .lowerBack],
            exclusionReason: "Avoids plank shoulder load and rapid hip/knee flexion."
        ),
        ExerciseItem(
            id: "highKnees",
            name: "High Knees",
            sourceURL: aceLibraryURL,
            category: .cardio,
            equipment: .none,
            shortCue: "March or jog in place, lift knees comfortably toward hip height, pump arms.",
            steps: [
                "Stand tall with feet hip-width apart and core lightly braced.",
                "Lift one knee smoothly toward hip height while swinging the opposite arm.",
                "Lower that foot softly and switch to the other knee in a steady march or light jog.",
                "Keep your torso upright without leaning back."
            ],
            safetyNote: "March without jumping for a gentle low-impact pace.",
            isTimedHold: false,
            excludedBy: [.knee],
            exclusionReason: "Avoids repetitive high-knee flexion and landing impact."
        ),
        ExerciseItem(
            id: "stepUps",
            name: "Step-Ups",
            sourceURL: aceLibraryURL,
            category: .cardio,
            equipment: .none,
            shortCue: "Place whole foot on low step, press up tall, step down smoothly, alternate.",
            steps: [
                "Stand facing a sturdy low step or bottom stair with torso upright.",
                "Place your entire leading foot firmly on top of the step.",
                "Press through your leading heel to stand up tall, bringing the other foot up.",
                "Step back down with control and alternate legs."
            ],
            safetyNote: "Use a low, stable step and keep your knee tracking over your toes.",
            isTimedHold: false,
            excludedBy: [.knee],
            exclusionReason: "Avoids repeated loaded step-up knee flexion."
        ),
        ExerciseItem(
            id: "twoHandedKettlebellSwing",
            name: "Two-Handed Kettlebell Swing",
            sourceURL: aceKettlebellURL,
            category: .cardio,
            equipment: .kettlebell,
            shortCue: "Hinge at hips with flat back, snap hips forward to float kettlebell to chest height.",
            steps: [
                "Stand with feet slightly wider than shoulders, holding a light kettlebell with both hands.",
                "Hinge back at the hips with knees soft and spine neutral.",
                "Drive your hips forward to stand tall, letting the kettlebell swing to chest height.",
                "Let it swing back between your thighs as you hinge again smoothly."
            ],
            safetyNote: "Use your hips rather than your lower back; stop if you feel back strain.",
            isTimedHold: false,
            excludedBy: [.lowerBack, .shoulder],
            exclusionReason: "Avoids ballistic hip-hinge and anterior shoulder load."
        ),
        ExerciseItem(
            id: "singleArmKettlebellSwing",
            name: "Single-Arm Kettlebell Swing",
            sourceURL: aceKettlebellURL,
            category: .cardio,
            equipment: .kettlebell,
            shortCue: "One hand on kettlebell, hinge hips back, drive tall to chest height, keep shoulders square.",
            steps: [
                "Stand with feet wider than hip-width, holding a light kettlebell in one hand.",
                "Hinge at the hips with a flat back while keeping your shoulders square.",
                "Snap your hips forward to stand tall, guiding the kettlebell to chest height.",
                "Control the backswing between your knees and switch hands only when rested."
            ],
            safetyNote: "Start with a light weight and master two-handed swings first.",
            isTimedHold: false,
            excludedBy: [.lowerBack, .shoulder],
            exclusionReason: "Avoids unilateral ballistic hip-hinge and shoulder load."
        )
    ]
}
