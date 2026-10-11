/// Textos da carga total. `loadKg` armazenado e enviado à API é sempre o
/// TOTAL (soma dos dois lados e da barra), nunca a carga de um lado só.
const totalLoadLabel = 'Carga total (kg)';

/// Ajuda curta, sempre visível junto dos campos de carga.
const totalLoadHelp =
    'Some os dois lados e a barra. Ex.: 30 kg de cada lado + barra de 20 kg = 80 kg.';

/// Erro de validação do campo de carga.
const totalLoadInvalidMessage =
    'Informe a carga total em kg (entre 0 e 2000), somando os dois lados e a barra.';

/// Erro quando alguma série tem repetições ou carga total inválidas.
const totalLoadSetsInvalidMessage =
    'Confira as repetições e a carga total (kg) das séries.';

/// Rótulo semântico do campo de carga.
const totalLoadSemanticsLabel =
    'Carga total em quilos, somando os dois lados e a barra';

/// Valor exibido em resumos e histórico, ex.: "80 kg (total)".
String totalLoadDisplay(String formattedKg) => '$formattedKg kg (total)';
