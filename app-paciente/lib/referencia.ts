// Leitura do valor e da faixa de referência que o laboratório enviou.
// Sem dependências do React Native: os testes rodam direto no Node (tests/app).

export type Situacao = 'abaixo' | 'dentro' | 'acima';

/** "5,2", "5.2" ou 5.2 viram 5.2. Texto que não é número vira null. */
export function numeroDoValor(valor: unknown): number | null {
  if (typeof valor === 'number') return Number.isFinite(valor) ? valor : null;
  if (typeof valor !== 'string') return null;
  const texto = valor.trim().replace(',', '.');
  if (!/^-?\d+(\.\d+)?$/.test(texto)) return null;
  return Number(texto);
}

/** Separa o sinal do resultado: "< 0.5" vira { sinal: '<', numero: 0.5 }. Sem sinal, sinal fica ''. */
export function lerResultado(valor: unknown): { sinal: '' | '<' | '>'; numero: number } | null {
  const partes = typeof valor === 'string' ? valor.trim().match(/^([<>])\s*(.+)$/) : null;
  const numero = numeroDoValor(partes ? partes[2] : valor);
  return numero === null ? null : { sinal: (partes?.[1] ?? '') as '' | '<' | '>', numero };
}

/**
 * Faixa no formato do portal ("3.5 - 5.1", "70 a 99", "4000 – 11000") ou de um lado só
 * ("< 190", "> 40"). O limite conta como dentro: 190 com referência "< 190" não vira "acima".
 */
export function lerFaixa(ref: unknown): { minimo: number; maximo: number } | null {
  if (typeof ref !== 'string') return null;
  const limite = ref.trim().match(/^([<>]|≤|≥)\s*(\d+(?:[.,]\d+)?)$/);
  if (limite) {
    const numero = numeroDoValor(limite[2]);
    if (numero === null) return null;
    return limite[1] === '<' || limite[1] === '≤'
      ? { minimo: Number.NEGATIVE_INFINITY, maximo: numero }
      : { minimo: numero, maximo: Number.POSITIVE_INFINITY };
  }
  const partes = ref.trim().match(/^(\d+(?:[.,]\d+)?)\s*(?:-|–|—|a|até)\s*(\d+(?:[.,]\d+)?)$/i);
  if (!partes) return null;
  const minimo = numeroDoValor(partes[1]);
  const maximo = numeroDoValor(partes[2]);
  if (minimo === null || maximo === null || minimo > maximo) return null;
  return { minimo, maximo };
}

/**
 * Onde o valor fica em relação à referência do laudo. null quando não dá para saber:
 * "< 5" com referência "3 - 7" pode estar abaixo ou dentro.
 */
export function situacaoDoValor(valor: unknown, ref: unknown): Situacao | null {
  const resultado = lerResultado(valor);
  const faixa = lerFaixa(ref);
  if (!resultado || !faixa) return null;
  const { sinal, numero } = resultado;
  if (sinal === '<') {
    if (numero <= faixa.minimo) return 'abaixo';
    return faixa.minimo === Number.NEGATIVE_INFINITY && numero <= faixa.maximo ? 'dentro' : null;
  }
  if (sinal === '>') {
    if (numero >= faixa.maximo) return 'acima';
    return faixa.maximo === Number.POSITIVE_INFINITY && numero >= faixa.minimo ? 'dentro' : null;
  }
  if (numero < faixa.minimo) return 'abaixo';
  if (numero > faixa.maximo) return 'acima';
  return 'dentro';
}

export const TEXTO_SITUACAO: Record<Situacao, string> = {
  abaixo: 'Abaixo da referência',
  dentro: 'Dentro da referência',
  acima: 'Acima da referência',
};

/**
 * Mostra os números de um valor ou de uma faixa no jeito brasileiro: "14.2" vira "14,2",
 * "245000" vira "245.000" e "0.7 - 1.3" vira "0,7 - 1,3". Só muda a escrita, nunca o número:
 * as casas decimais ficam como o laboratório mandou. Texto sem número ("Negativo") fica igual.
 * O portal grava com ponto decimal e sem milhar, então um ponto aqui é sempre decimal.
 */
export function formatarNumeros(texto: unknown): string {
  if (texto === null || texto === undefined) return '';
  return String(texto).replace(/\d+(?:[.,]\d+)?/g, (numero) => {
    const [inteiro, decimal] = numero.split(/[.,]/);
    const comMilhar = inteiro.length > 3 ? inteiro.replace(/\B(?=(\d{3})+(?!\d))/g, '.') : inteiro;
    return decimal === undefined ? comMilhar : `${comMilhar},${decimal}`;
  });
}
