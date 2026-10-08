/// Rotinas pré-definidas (sem IA) por modalidade principal e perfil de treino.
///
/// Perfil 1 = totalmente saudável … 4 = treino adaptado. O perfil só ajusta
/// intensidade e duração; não é orientação médica.
const _intensity = {1: 'high', 2: 'moderate', 3: 'light', 4: 'gentle'};
const _minutes = {1: 60, 2: 50, 3: 40, 4: 30};

const _routines = <String, List<Map<String, Object>>>{
  'strength': [
    {
      'title': 'Corpo inteiro A',
      'focus': 'Full body',
      'steps': ['Agachamento', 'Supino', 'Remada curvada', 'Prancha'],
    },
    {
      'title': 'Superiores e core',
      'focus': 'Upper body',
      'steps': ['Desenvolvimento', 'Puxada alta', 'Rosca direta', 'Abdominal'],
    },
  ],
  'running': [
    {
      'title': 'Corrida contínua',
      'focus': 'Base aeróbica',
      'steps': [
        'Aquecimento 5 min',
        'Corrida em ritmo confortável',
        'Desaquecimento 5 min',
      ],
    },
    {
      'title': 'Intervalado leve',
      'focus': 'Velocidade',
      'steps': [
        'Aquecimento 5 min',
        'Tiros curtos com pausa ativa',
        'Desaquecimento 5 min',
      ],
    },
  ],
  'cycling': [
    {
      'title': 'Pedal de base',
      'focus': 'Base aeróbica',
      'steps': ['Aquecimento 5 min', 'Pedal constante', 'Desaquecimento 5 min'],
    },
    {
      'title': 'Pedal com subidas',
      'focus': 'Força de pernas',
      'steps': [
        'Aquecimento 5 min',
        'Blocos em subida',
        'Desaquecimento 5 min',
      ],
    },
  ],
  'swimming': [
    {
      'title': 'Nado contínuo',
      'focus': 'Resistência',
      'steps': ['Aquecimento solto', 'Séries de nado contínuo', 'Soltar 200 m'],
    },
    {
      'title': 'Técnica e pernada',
      'focus': 'Técnica',
      'steps': ['Educativos de braçada', 'Pernada com prancha', 'Nado solto'],
    },
  ],
  'football': [
    {
      'title': 'Condicionamento para futebol',
      'focus': 'Resistência e agilidade',
      'steps': [
        'Mobilidade',
        'Circuito de agilidade',
        'Trotes com mudança de direção',
      ],
    },
    {
      'title': 'Fundamentos com bola',
      'focus': 'Técnica',
      'steps': ['Passes', 'Condução de bola', 'Finalização'],
    },
  ],
  'martial_arts': [
    {
      'title': 'Fundamentos e condicionamento',
      'focus': 'Técnica e fôlego',
      'steps': [
        'Mobilidade',
        'Golpes e deslocamento no ar',
        'Circuito de core',
      ],
    },
    {
      'title': 'Mobilidade e força funcional',
      'focus': 'Funcional',
      'steps': ['Mobilidade de quadril', 'Flexão e agachamento', 'Alongamento'],
    },
  ],
};

/// Monta as sugestões para o perfil de treino (1-4) e a modalidade principal.
List<Map<String, Object?>> workoutSuggestionsFor({
  required int trainingProfile,
  required String primarySport,
}) {
  final routines = _routines[primarySport] ?? const [];
  return [
    for (final routine in routines)
      {
        ...routine,
        'sport': primarySport,
        'intensity': _intensity[trainingProfile],
        'durationMinutes': _minutes[trainingProfile],
      },
  ];
}
