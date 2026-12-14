import Foundation
import PulseDomain

/// Ce qu'il faut savoir d'un muscle : où il se trouve, ce qu'il fait, et comment le cibler. En français et en anglais.
public struct MuscleGuide: Sendable, Equatable {
    /// Les parties du muscle et où elles se trouvent.
    public var anatomy: LocalizedText
    /// Ce qu'il fait, en une phrase : le rôle montré sous son nom dans la fiche d'un exercice.
    public var function: LocalizedText
    /// Deux conseils pour le cibler.
    public var tips: LocalizedList

    public init(anatomy: LocalizedText, function: LocalizedText, tips: LocalizedList) {
        self.anatomy = anatomy
        self.function = function
        self.tips = tips
    }
}

extension Muscle {
    /// La fiche du muscle.
    public var guide: MuscleGuide {
        MuscleGuide.all[self] ?? MuscleGuide(anatomy: LocalizedText(fr: ""), function: LocalizedText(fr: ""),
                                             tips: LocalizedList(fr: []))
    }
}

extension MuscleGuide {
    // swiftlint:disable line_length
    static let all: [Muscle: MuscleGuide] = [
        .chest: MuscleGuide(
            anatomy: LocalizedText(fr: "Grand pectoral (faisceaux haut, milieu et bas) et petit pectoral, sur l'avant de la poitrine.",
                                   en: "Pectoralis major (upper, middle and lower fibres) and pectoralis minor, across the front of the chest."),
            function: LocalizedText(fr: "Rapproche le bras du corps et le pousse vers l'avant : pousser, serrer les bras.",
                                    en: "Brings the arm across the body and pushes it forward: pressing, hugging motions."),
            tips: LocalizedList(fr: ["Le haut travaille plus sur banc incliné à 30°, le bas sur un mouvement vers le bas (dips, poulie haute).",
                                     "Une amplitude complète, avec l'étirement en bas, compte plus que la charge."],
                                en: ["The upper part works more on a 30° incline, the lower part on downward presses (dips, high cable).",
                                     "A full range with a deep stretch at the bottom matters more than the load."])),
        .frontDelts: MuscleGuide(
            anatomy: LocalizedText(fr: "Faisceau avant du deltoïde, à l'avant de l'épaule.",
                                   en: "Front head of the deltoid, at the front of the shoulder."),
            function: LocalizedText(fr: "Lève le bras devant soi et aide à chaque poussée : développés, pompes, dips.",
                                    en: "Raises the arm in front of you and helps every press: bench, push-ups, dips."),
            tips: LocalizedList(fr: ["Les développés le travaillent déjà beaucoup : il a rarement besoin d'isolation.",
                                     "Le développé incliné et le développé militaire le sollicitent le plus."],
                                en: ["Pressing already works it a lot: it rarely needs isolation work.",
                                     "Incline and overhead presses load it the most."])),
        .sideDelts: MuscleGuide(
            anatomy: LocalizedText(fr: "Faisceau du milieu du deltoïde, sur le côté de l'épaule.",
                                   en: "Middle head of the deltoid, on the side of the shoulder."),
            function: LocalizedText(fr: "Écarte le bras sur le côté ; c'est lui qui élargit la carrure.",
                                    en: "Lifts the arm out to the side; it's what makes the shoulders look wider."),
            tips: LocalizedList(fr: ["Les élévations latérales le ciblent le mieux, avec une charge légère et contrôlée.",
                                     "Les développés le touchent peu : il lui faut son propre travail."],
                                en: ["Lateral raises target it best, with a light, controlled load.",
                                     "Presses barely reach it: it needs its own work."])),
        .rearDelts: MuscleGuide(
            anatomy: LocalizedText(fr: "Faisceau arrière du deltoïde, à l'arrière de l'épaule.",
                                   en: "Rear head of the deltoid, at the back of the shoulder."),
            function: LocalizedText(fr: "Tire le bras vers l'arrière et tourne l'épaule vers l'extérieur ; il équilibre les poussées.",
                                    en: "Pulls the arm back and turns the shoulder outward; it balances all the pressing."),
            tips: LocalizedList(fr: ["L'oiseau, le face pull et les tirages coudes ouverts le ciblent.",
                                     "Le renforcer aide la posture et protège l'épaule quand on fait beaucoup de développés."],
                                en: ["Reverse flyes, face pulls and wide-elbow rows target it.",
                                     "Strengthening it helps posture and protects the shoulder when you press a lot."])),
        .traps: MuscleGuide(
            anatomy: LocalizedText(fr: "Trapèze : du cou au milieu du dos, en trois parties (haut, milieu, bas).",
                                   en: "Trapezius: from the neck to the mid back, in three parts (upper, middle, lower)."),
            function: LocalizedText(fr: "Hausse, serre et abaisse les omoplates ; stabilise les épaules sous la charge.",
                                    en: "Shrugs, squeezes and lowers the shoulder blades; steadies the shoulders under load."),
            tips: LocalizedList(fr: ["Le haut travaille au soulevé de terre et aux shrugs, le milieu aux tirages coudes ouverts.",
                                     "Le bas aide à garder les épaules basses au développé."],
                                en: ["The upper part works in deadlifts and shrugs, the middle in wide-elbow rows.",
                                     "The lower part helps keep the shoulders down when pressing."])),
        .lats: MuscleGuide(
            anatomy: LocalizedText(fr: "Grand dorsal : le plus large muscle du dos, du bassin jusqu'au haut du bras.",
                                   en: "Latissimus dorsi: the widest back muscle, from the pelvis to the upper arm."),
            function: LocalizedText(fr: "Ramène le bras vers le bas et vers l'arrière : tractions, tirages, rowing.",
                                    en: "Pulls the arm down and back: pull-ups, pulldowns, rows."),
            tips: LocalizedList(fr: ["Tirer les coudes vers les hanches plutôt que tirer avec les mains le met mieux au travail.",
                                     "Laisser les bras bien s'étirer en haut du tirage vertical."],
                                en: ["Driving the elbows towards the hips, rather than pulling with the hands, works it better.",
                                     "Let the arms stretch fully at the top of a pulldown."])),
        .upperBack: MuscleGuide(
            anatomy: LocalizedText(fr: "Rhomboïdes, milieu des trapèzes et petits muscles entre les omoplates.",
                                   en: "Rhomboids, middle traps and the small muscles between the shoulder blades."),
            function: LocalizedText(fr: "Serre et stabilise les omoplates ; donne de l'épaisseur au dos.",
                                    en: "Squeezes and steadies the shoulder blades; gives the back its thickness."),
            tips: LocalizedList(fr: ["Les tirages horizontaux coudes ouverts le ciblent le plus.",
                                     "Marquer une courte pause omoplates serrées en fin de tirage."],
                                en: ["Horizontal rows with the elbows out target it most.",
                                     "Pause briefly with the shoulder blades squeezed at the end of each row."])),
        .lowerBack: MuscleGuide(
            anatomy: LocalizedText(fr: "Érecteurs du rachis, le long de la colonne dans le bas du dos.",
                                   en: "Spinal erectors, running along the spine in the lower back."),
            function: LocalizedText(fr: "Garde le dos droit sous la charge et redresse le buste.",
                                    en: "Keeps the back straight under load and straightens the torso."),
            tips: LocalizedList(fr: ["Il travaille déjà en gainage au squat, au soulevé de terre et au rowing.",
                                     "Le travail direct (extensions du dos) se fait léger et contrôlé."],
                                en: ["Squats, deadlifts and rows already work it as a stabiliser.",
                                     "Direct work (back extensions) stays light and controlled."])),
        .biceps: MuscleGuide(
            anatomy: LocalizedText(fr: "Biceps à deux chefs (long à l'extérieur, court à l'intérieur), avec le brachial dessous.",
                                   en: "Two-headed biceps (long head outside, short head inside), with the brachialis underneath."),
            function: LocalizedText(fr: "Plie le coude et tourne la paume vers le haut ; aide à tous les tirages.",
                                    en: "Bends the elbow and turns the palm up; helps every pull."),
            tips: LocalizedList(fr: ["Bras derrière le corps (curl incliné, bayésien) : la longue portion est plus étirée.",
                                     "La prise marteau déplace le travail vers le brachial et l'avant-bras."],
                                en: ["Arm behind the body (incline or Bayesian curl): the long head is more stretched.",
                                     "A hammer grip shifts the work to the brachialis and forearm."])),
        .triceps: MuscleGuide(
            anatomy: LocalizedText(fr: "Triceps à trois chefs (long, latéral, médial), à l'arrière du bras : les deux tiers du bras.",
                                   en: "Three-headed triceps (long, lateral, medial) at the back of the arm: two thirds of the arm."),
            function: LocalizedText(fr: "Tend le coude et finit chaque poussée ; le chef long aide aussi à baisser le bras.",
                                    en: "Straightens the elbow and finishes every press; the long head also helps lower the arm."),
            tips: LocalizedList(fr: ["Bras au-dessus de la tête : le chef long est étiré et travaille le plus.",
                                     "Le développé prise serrée et les dips le chargent lourd."],
                                en: ["Arms overhead: the long head is stretched and works the most.",
                                     "Close-grip bench and dips load it heavy."])),
        .forearms: MuscleGuide(
            anatomy: LocalizedText(fr: "Fléchisseurs à l'intérieur, extenseurs sur le dessus, et le brachio-radial près du coude.",
                                   en: "Flexors on the inside, extensors on top, and the brachioradialis near the elbow."),
            function: LocalizedText(fr: "Ferme la main, plie et tend le poignet, aide à plier le coude.",
                                    en: "Closes the hand, bends and straightens the wrist, helps bend the elbow."),
            tips: LocalizedList(fr: ["Les tirages et le soulevé de terre les travaillent déjà par la poigne.",
                                     "Le curl inversé et les flexions du poignet les ciblent directement."],
                                en: ["Pulls and deadlifts already train them through your grip.",
                                     "Reverse curls and wrist curls target them directly."])),
        .abs: MuscleGuide(
            anatomy: LocalizedText(fr: "Grand droit de l'abdomen et transverse, à l'avant du ventre.",
                                   en: "Rectus abdominis and transverse abdominis, at the front of the belly."),
            function: LocalizedText(fr: "Enroule le buste et gaine le tronc pour transmettre la force entre le haut et le bas.",
                                    en: "Curls the torso and braces the trunk so force passes between upper and lower body."),
            tips: LocalizedList(fr: ["Enrouler (crunch) et gainer (planche) sont deux rôles différents : faire les deux.",
                                     "Expirer à fond en fin d'enroulement aide à contracter plus fort."],
                                en: ["Curling (crunches) and bracing (planks) are two different jobs: do both.",
                                     "Breathing out fully at the end of the curl helps you contract harder."])),
        .obliques: MuscleGuide(
            anatomy: LocalizedText(fr: "Obliques externe et interne, sur les côtés du ventre.",
                                   en: "External and internal obliques, on the sides of the belly."),
            function: LocalizedText(fr: "Font tourner et pencher le buste, et l'empêchent de tourner sous la charge.",
                                    en: "Rotate and bend the torso, and stop it twisting under load."),
            tips: LocalizedList(fr: ["Le Pallof press et la planche latérale travaillent l'anti-rotation.",
                                     "Les mouvements à une main (rowing, port de charge) les sollicitent aussi."],
                                en: ["Pallof presses and side planks train anti-rotation.",
                                     "One-handed moves (rows, carries) work them too."])),
        .quads: MuscleGuide(
            anatomy: LocalizedText(fr: "Quatre muscles à l'avant de la cuisse, dont le droit fémoral qui croise aussi la hanche.",
                                   en: "Four muscles at the front of the thigh, including the rectus femoris, which also crosses the hip."),
            function: LocalizedText(fr: "Tend le genou : se relever, monter une marche, pousser le sol.",
                                    en: "Straightens the knee: standing up, climbing a step, driving into the floor."),
            tips: LocalizedList(fr: ["Genoux qui avancent loin devant les pieds (talons surélevés, hack squat) : plus de quadriceps.",
                                     "Le droit fémoral s'étire mieux à l'extension des jambes, dossier incliné en arrière."],
                                en: ["Knees travelling far past the toes (heels raised, hack squat): more quads.",
                                     "The rectus femoris stretches best on leg extensions with the seat reclined."])),
        .hamstrings: MuscleGuide(
            anatomy: LocalizedText(fr: "Trois muscles à l'arrière de la cuisse, du bassin jusque sous le genou.",
                                   en: "Three muscles at the back of the thigh, from the pelvis to just below the knee."),
            function: LocalizedText(fr: "Plient le genou et ouvrent la hanche : freinent la course, relèvent le buste.",
                                    en: "Bend the knee and extend the hip: they brake when running and lift the torso."),
            tips: LocalizedList(fr: ["Deux rôles à travailler : plier le genou (leg curl) et ouvrir la hanche (soulevé roumain).",
                                     "Le leg curl assis les travaille plus étirés que l'allongé."],
                                en: ["Train both jobs: bending the knee (leg curl) and extending the hip (Romanian deadlift).",
                                     "Seated leg curls work them more stretched than lying ones."])),
        .glutes: MuscleGuide(
            anatomy: LocalizedText(fr: "Grand, moyen et petit fessier, du bassin au haut de la cuisse.",
                                   en: "Gluteus maximus, medius and minimus, from the pelvis to the top of the thigh."),
            function: LocalizedText(fr: "Ouvrent la hanche et stabilisent le bassin : se relever, sauter, tenir sur une jambe.",
                                    en: "Extend the hip and steady the pelvis: standing up, jumping, balancing on one leg."),
            tips: LocalizedList(fr: ["Hip thrust et soulevé roumain ciblent le grand fessier ; les abductions, le moyen.",
                                     "Les fentes à grand pas et le squat profond le travaillent étiré."],
                                en: ["Hip thrusts and Romanian deadlifts target the maximus; abductions, the medius.",
                                     "Long-stride lunges and deep squats work it in the stretch."])),
        .adductors: MuscleGuide(
            anatomy: LocalizedText(fr: "Groupe de muscles à l'intérieur de la cuisse, du pubis au fémur.",
                                   en: "A group of muscles on the inner thigh, from the pubic bone to the thigh bone."),
            function: LocalizedText(fr: "Rapprochent les jambes et aident à remonter du squat profond.",
                                    en: "Bring the legs together and help you rise out of a deep squat."),
            tips: LocalizedList(fr: ["Le squat pieds larges et le soulevé de terre sumo les chargent lourd.",
                                     "La planche de Copenhague les renforce et protège l'aine."],
                                en: ["Wide-stance squats and sumo deadlifts load them heavy.",
                                     "The Copenhagen plank strengthens them and protects the groin."])),
        .abductors: MuscleGuide(
            anatomy: LocalizedText(fr: "Moyen et petit fessier, avec le tenseur du fascia lata, sur le côté de la hanche.",
                                   en: "Gluteus medius and minimus, with the tensor fasciae latae, on the side of the hip."),
            function: LocalizedText(fr: "Écartent la jambe et gardent le bassin droit en appui sur une jambe.",
                                    en: "Move the leg out to the side and keep the pelvis level on one leg."),
            tips: LocalizedList(fr: ["Utiles quand les genoux rentrent vers l'intérieur au squat.",
                                     "La marche latérale (élastique aux pieds) et l'abduction allongé les ciblent."],
                                en: ["Useful when the knees cave in during squats.",
                                     "Lateral band walks (band at the feet) and side-lying abductions target them."])),
        .calves: MuscleGuide(
            anatomy: LocalizedText(fr: "Gastrocnémien (la partie visible, deux chefs) et soléaire, dessous.",
                                   en: "Gastrocnemius (the visible part, two heads) and the soleus underneath."),
            function: LocalizedText(fr: "Tendent la cheville : se mettre sur la pointe, pousser à la course et au saut.",
                                    en: "Point the ankle: rising onto your toes, pushing off when running and jumping."),
            tips: LocalizedList(fr: ["Jambes tendues : surtout le gastrocnémien ; genoux fléchis (assis) : surtout le soléaire.",
                                     "Une pause en bas, en étirement, et l'amplitude complète leur réussissent."],
                                en: ["Straight legs: mostly the gastrocnemius; bent knees (seated): mostly the soleus.",
                                     "A pause in the stretch at the bottom and a full range work well for them."])),
        .hipFlexors: MuscleGuide(
            anatomy: LocalizedText(fr: "Psoas iliaque et droit fémoral, à l'avant de la hanche.",
                                   en: "Iliopsoas and rectus femoris, at the front of the hip."),
            function: LocalizedText(fr: "Lèvent la cuisse vers le buste : marcher, courir, relever les jambes.",
                                    en: "Lift the thigh towards the torso: walking, running, leg raises."),
            tips: LocalizedList(fr: ["Souvent raides quand on reste assis longtemps : les étirer aide la posture.",
                                     "Au relevé de jambes, ils lèvent ; les abdos travaillent si le bassin s'enroule."],
                                en: ["Often tight after long hours sitting: stretching them helps posture.",
                                     "In leg raises they do the lifting; the abs work only if the pelvis curls up."]))
    ]
    // swiftlint:enable line_length
}
