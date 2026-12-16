import { expect, test } from '@playwright/test';
import { validateAndNormalizeCharacter } from '../../rpg_backend/lib/characterRules.js';
import { replaceMetadataBlock } from '../../rpg_backend/lib/catalogStore.js';
import { withSystemRules } from '../../rpg_backend/lib/systemCatalog.js';

test('criação com o validador oficial, edição e abas em ambas as paletas', async ({ page }, testInfo) => {
  const race = { id: 'race', category: 'Racas', name: 'Lizardfolk', metadata: { type: 'race' } };
  race.description = replaceMetadataBlock('', race.metadata);
  const catalog = withSystemRules({ entries: [race, { id: 'barbarian', name: 'Bárbaro', category: 'Classes' }] });
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.addInitScript(() => {
    sessionStorage.setItem('rpg-auth-session', JSON.stringify({
      token: 'test', expiresAt: new Date(Date.now() + 3600000).toISOString(),
      user: { id: 'local', displayName: 'Teste', role: 'player' },
    }));
    localStorage.setItem('rpg-theme', 'light');
  });
  let saved = null;
  await page.route('http://localhost:8787/catalog*', route => route.fulfill({ json: { ok: true, catalog } }));
  await page.route('http://localhost:8787/characters', route => {
    if (route.request().method() === 'POST') {
      saved = validateAndNormalizeCharacter(route.request().postDataJSON().character, catalog, { previous: saved });
      return route.fulfill({ json: { ok: true, character: saved } });
    }
    return route.fulfill({ json: { ok: true, characters: saved ? [saved] : [], publicCharacters: [] } });
  });
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(process.env.RPG_WEB_URL || 'http://localhost:3000');
  const next = () => page.getByRole('button', { name: 'Continuar', exact: true }).click();
  const fits = async label => {
    expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth), label).toBeLessThanOrEqual(1);
  };
  await page.getByRole('button', { name: 'Criar personagem' }).first().click();
  await page.getByLabel('Nome do personagem').fill('Guardião das Estrelas do Norte');
  await page.getByLabel('Nome do jogador').fill('Teste');
  for (let step = 0; step < 10; step++) {
    if (step === 2) await page.getByText('Lizardfolk', { exact: true }).first().click();
    if (step === 3) await page.getByText('Bárbaro', { exact: true }).first().click();
    if (step === 6) {
      await expect(page.getByRole('button', { name: /Híbrido/ })).toHaveCount(0);
      await page.getByRole('button', { name: 'Rolagem d12' }).click();
      await page.getByLabel('Resultado do dado de vida no nível 1').fill('7');
      await page.getByRole('button', { name: 'Confirmar e calcular vida do nível 1' }).click();
    }
    await fits('Etapa ' + (step + 1));
    await next();
  }
  await page.getByRole('button', { name: 'Salvar ficha' }).click();
  const nav = page.getByRole('navigation', { name: 'Seções da ficha' });
  await expect(nav).toBeVisible();
  expect(saved.maxHp).toBe(31);
  const history = saved.levelHistory;
  for (const width of [320, 390, 820, 1280]) {
    await page.setViewportSize({ width, height: 860 });
    if (width === 820) await page.getByRole('button', { name: 'Ativar tema escuro' }).click();
    for (const name of ['Resumo', 'Combate', 'Magias', 'Evolução', 'Itens', 'História']) {
      await nav.getByRole('button', { name, exact: true }).click();
      await fits(width + ' ' + name);
      if (name === 'Resumo' && [390, 1280].includes(width)) {
        await page.evaluate(() => window.scrollTo(0, 0));
        await page.screenshot({ path: testInfo.outputPath(`resumo-${width}.png`) });
      }
    }
  }
  await page.locator('.sheetHeader').getByRole('button', { name: 'Editar' }).click();
  await page.locator('.wizardSteps button').nth(6).click();
  await expect(page.getByText('Vida registrada no nível 1: 31 HP')).toBeVisible();
  await page.locator('.wizardSteps button').last().click();
  await page.getByRole('button', { name: 'Salvar ficha' }).click();
  await expect(nav).toBeVisible();
  expect(saved.levelHistory).toEqual(history);
  expect(errors).toEqual([]);
});
