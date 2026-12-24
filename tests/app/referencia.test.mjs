// Testes da leitura de valor e referência do app (app-paciente/lib/referencia.ts).
// Rodar: node --experimental-strip-types --test "tests/app/*.test.mjs"
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { formatarNumeros, lerFaixa, lerResultado, numeroDoValor, situacaoDoValor } from '../../app-paciente/lib/referencia.ts';

test('valor com vírgula ou ponto vira número', () => {
  assert.equal(numeroDoValor('5,2'), 5.2);
  assert.equal(numeroDoValor('5.2'), 5.2);
  assert.equal(numeroDoValor(95), 95);
  assert.equal(numeroDoValor(' 140 '), 140);
});

test('texto que não é número não vira valor', () => {
  assert.equal(numeroDoValor('reagente'), null);
  assert.equal(numeroDoValor('<0,5'), null);
  assert.equal(numeroDoValor(''), null);
  assert.equal(numeroDoValor(undefined), null);
  assert.equal(numeroDoValor(Number.NaN), null);
});

test('faixa nos formatos do portal e do laudo', () => {
  assert.deepEqual(lerFaixa('3.5 - 5.1'), { minimo: 3.5, maximo: 5.1 });
  assert.deepEqual(lerFaixa('70 a 99'), { minimo: 70, maximo: 99 });
  assert.deepEqual(lerFaixa('4000 – 11000'), { minimo: 4000, maximo: 11000 });
  assert.deepEqual(lerFaixa('0,7 a 1,3'), { minimo: 0.7, maximo: 1.3 });
});

test('faixa estranha não é usada', () => {
  assert.equal(lerFaixa(''), null);
  assert.equal(lerFaixa('Desejável: < 190'), null);
  assert.equal(lerFaixa('99 - 70'), null);
  assert.equal(lerFaixa(undefined), null);
});

test('situação do valor em relação à referência', () => {
  assert.equal(situacaoDoValor('3,1', '3.5 - 5.1'), 'abaixo');
  assert.equal(situacaoDoValor(4.3, '3.5 - 5.1'), 'dentro');
  assert.equal(situacaoDoValor('3.5', '3.5 - 5.1'), 'dentro');
  assert.equal(situacaoDoValor('120', '70 a 99'), 'acima');
  assert.equal(situacaoDoValor('120', ''), null);
  assert.equal(situacaoDoValor('reagente', '70 a 99'), null);
});

test('números aparecem no formato brasileiro', () => {
  assert.equal(formatarNumeros('14.2'), '14,2');
  assert.equal(formatarNumeros(245000), '245.000');
  assert.equal(formatarNumeros('6800'), '6.800');
  assert.equal(formatarNumeros('0.9'), '0,9');
  assert.equal(formatarNumeros('12 - 17.5'), '12 - 17,5');
  assert.equal(formatarNumeros('150000 - 450000'), '150.000 - 450.000');
  assert.equal(formatarNumeros('1234.50'), '1.234,50');
  assert.equal(formatarNumeros('0,7 a 1,3'), '0,7 a 1,3');
  assert.equal(formatarNumeros('140'), '140');
  assert.equal(formatarNumeros('Negativo'), 'Negativo');
  assert.equal(formatarNumeros(undefined), '');
});

test('referência de um lado só', () => {
  assert.deepEqual(lerFaixa('< 190'), { minimo: Number.NEGATIVE_INFINITY, maximo: 190 });
  assert.deepEqual(lerFaixa('> 40'), { minimo: 40, maximo: Number.POSITIVE_INFINITY });
  assert.equal(situacaoDoValor('186', '< 190'), 'dentro');
  assert.equal(situacaoDoValor('190', '< 190'), 'dentro');
  assert.equal(situacaoDoValor('240', '< 190'), 'acima');
  assert.equal(situacaoDoValor('35', '> 40'), 'abaixo');
  assert.equal(lerFaixa('< abc'), null);
  assert.equal(formatarNumeros('< 1500'), '< 1.500');
});

test('sinal do resultado aparece e entra na comparação', () => {
  assert.deepEqual(lerResultado('< 0.5'), { sinal: '<', numero: 0.5 });
  assert.deepEqual(lerResultado(95), { sinal: '', numero: 95 });
  assert.equal(lerResultado('reagente'), null);
  assert.equal(formatarNumeros('< 0.5'), '< 0,5');
  assert.equal(situacaoDoValor('< 0.5', '< 5'), 'dentro');
  assert.equal(situacaoDoValor('< 0.01', '0.4 - 4'), 'abaixo');
  assert.equal(situacaoDoValor('< 5', '3 - 7'), null);
  assert.equal(situacaoDoValor('> 1000', '10 - 300'), 'acima');
  assert.equal(situacaoDoValor('> 90', '> 60'), 'dentro');
  assert.equal(situacaoDoValor('> 50', '> 60'), null);
});
