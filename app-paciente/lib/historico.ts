import { ehValorLaboratorial, Exame } from './exames';
import { lerResultado } from './referencia';

/** `texto` é o resultado como veio ("< 0.5"); `valor` é só o número, para a altura da barra. */
export type PontoHistorico = { data: string; valor: number; texto: string };

/**
 * Valores de um marcador (ex.: glicose) ao longo dos exames, do mais antigo ao mais novo.
 * Só junta valores na mesma unidade do exame mais recente: misturar mg/dL com mmol/L engana.
 * `examesDoMaisNovo` precisa vir ordenado do mais novo para o mais antigo.
 */
export function montarHistorico(examesDoMaisNovo: Exame[], marcador: string) {
  const leituras = examesDoMaisNovo
    .map((ex) => {
      const achado = ex.dadosClinicos?.find((m) => ehValorLaboratorial(m) && m.nome === marcador);
      const lido = achado ? lerResultado(achado.valor) : null;
      return lido && { data: ex.data, valor: lido.numero, texto: String(achado?.valor), uni: achado?.uni ?? '' };
    })
    .filter((item): item is PontoHistorico & { uni: string } => item !== null);

  const unidade = leituras[0]?.uni ?? '';
  const pontos: PontoHistorico[] = leituras
    .filter((item) => item.uni === unidade)
    .map(({ data, valor, texto }) => ({ data, valor, texto }))
    .reverse();

  return { pontos, unidade, omitiuValores: pontos.length < leituras.length };
}
