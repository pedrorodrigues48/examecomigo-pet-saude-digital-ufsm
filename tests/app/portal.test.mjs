// Conferência do portal (portal-laboratorio/app.js): como o valor digitado vira número.
// Rodar: node --test "tests/app/*.test.mjs"
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

// Carrega o script do navegador num contexto com o mínimo que ele usa ao ser lido.
const codigoFonte = readFileSync(new URL('../../portal-laboratorio/app.js', import.meta.url), 'utf8');
const contexto = vm.createContext({
    console: { warn() {}, error() {} },
    document: { addEventListener() {} },
    window: { location: { protocol: 'file:', hash: '' } },
});
vm.runInContext(`${codigoFonte}\nthis.lerNumero = lerNumero;`, contexto);
const { lerNumero } = contexto;

test('valor digitado com vírgula ou ponto vira o mesmo número', () => {
    assert.equal(lerNumero('14,2'), 14.2);
    assert.equal(lerNumero('14.2'), 14.2);
    assert.equal(lerNumero(' 6800 '), 6800);
    assert.equal(lerNumero('1.234,5'), 1234.5);
    assert.equal(lerNumero('4,500'), 4.5);
});

test('sinal de menor ou maior fica no valor', () => {
    assert.equal(lerNumero('< 0,5'), '< 0.5');
    assert.equal(lerNumero('>1000'), '> 1000');
});

test('valor que deixa dúvida ou não é número é recusado', () => {
    for (const texto of ['6.800', '245.000', '', 'abc', '14,2,1', '<', '< 6.800', '<< 5', undefined]) {
        assert.equal(lerNumero(texto), null);
    }
});
