#!/usr/bin/env node
/**
 * Importa tutores e pets exportados do SistemaPet para o Firestore do CasaPetZen.
 *
 * Uso:
 *   node importar.js --animais ../../docs/animais.xls --clientes ../../docs/clientes.xls
 *        → só PRÉVIA (lê o Firestore e mostra o que mudaria, não grava nada)
 *   node importar.js ... --gravar
 *        → grava de verdade
 *   node importar.js ... --offline
 *        → só lê as planilhas e mostra o relatório (não precisa da chave)
 *
 * Chave de serviço: Firebase Console → Configurações do projeto → Contas de
 * serviço → "Gerar nova chave privada". Salve como chave-servico.json nesta
 * pasta (já está no .gitignore) ou passe --chave <caminho>.
 *
 * Regras:
 *  - O vínculo é pelo código do SistemaPet (CdCliente / CdAnimal), gravado em
 *    sistemapet_id. Rodar de novo ATUALIZA, não duplica.
 *  - Tutores/pets já cadastrados à mão são vinculados pelo nome (sem acento).
 *  - Do cliente só entram nome, telefone e e-mail (CPF, RG e endereço ficam fora).
 *  - Nunca sobrescreve foto, alimentação nem o "Ativo" de quem já existe.
 *  - Nada é apagado: pets que sumiram do SistemaPet só aparecem no relatório.
 *  - mesmo_pet.json junta cadastros que são o MESMO cachorro (ex.: casal que
 *    cadastrou o pet duas vezes). O primeiro código fica como registro do app,
 *    com os outros tutores em outros_tutores; os demais ficam inativos, com
 *    mesclado_em apontando para ele. O relatório sugere novos casos.
 */

const fs = require('fs');
const path = require('path');
const readline = require('readline');

// ───────────────────────── argumentos ─────────────────────────

const args = process.argv.slice(2);
const opt = (nome, padrao) => {
  const i = args.indexOf(`--${nome}`);
  return i >= 0 && args[i + 1] && !args[i + 1].startsWith('--') ? args[i + 1] : padrao;
};
const flag = (nome) => args.includes(`--${nome}`);

const ARQ_ANIMAIS = opt('animais', path.join(__dirname, '../../docs/animais.xls'));
const ARQ_CLIENTES = opt('clientes', path.join(__dirname, '../../docs/clientes.xls'));
const ARQ_MESMO_PET = opt('mesmo-pet', path.join(__dirname, 'mesmo_pet.json'));
/** Chave: --chave, ou chave-servico.json aqui, ou o *adminsdk*.json em Key/. */
function acharChave() {
  const local = path.join(__dirname, 'chave-servico.json');
  if (fs.existsSync(local)) return local;
  const pasta = path.join(__dirname, '../../Key');
  if (fs.existsSync(pasta)) {
    const arq = fs.readdirSync(pasta).find((f) => /adminsdk.*\.json$/i.test(f));
    if (arq) return path.join(pasta, arq);
  }
  return local;
}
const CHAVE = opt('chave', acharChave());
const GRAVAR = flag('gravar');
const OFFLINE = flag('offline');

// ───────────────────────── utilitários ─────────────────────────

const ENTIDADES = { nbsp: ' ', amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };

function decodificar(html) {
  return html
    .replace(/<br\s*\/?>/gi, ' ')
    .replace(/<[^>]+>/g, '')
    .replace(/&(#\d+|#x[0-9a-f]+|\w+);/gi, (m, e) => {
      if (e[0] === '#') {
        const n = e[1] === 'x' || e[1] === 'X' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
        return String.fromCodePoint(n);
      }
      return ENTIDADES[e.toLowerCase()] ?? m;
    })
    .replace(/\s+/g, ' ')
    .trim();
}

/** As exportações do SistemaPet são HTML com extensão .xls; as linhas às
 *  vezes não têm <tr> de abertura, então separa pelo </tr>. */
function lerPlanilha(arquivo) {
  const html = fs.readFileSync(arquivo, 'utf8');
  const linhas = html
    .split(/<\/tr>/i)
    .map((seg) => [...seg.matchAll(/<t[hd][^>]*>([\s\S]*?)<\/t[hd]>/gi)].map((c) => decodificar(c[1])))
    .filter((l) => l.length);
  const cab = linhas[0];
  return linhas.slice(1).map((l) => Object.fromEntries(cab.map((c, i) => [c, l[i] ?? ''])));
}

const normalizar = (s) =>
  (s || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9 ]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

const MINUSCULAS = new Set(['de', 'da', 'do', 'das', 'dos', 'e']);

/** "LUCIANO HIDEKI SASAKI" → "Luciano Hideki Sasaki". Nomes já com
 *  maiúsculas e minúsculas ficam como estão. */
function arrumarNome(s) {
  const t = (s || '').replace(/\s+/g, ' ').trim();
  if (!t || t !== t.toUpperCase() || !/[A-ZÀ-Ý]/.test(t)) return t;
  return t
    .toLowerCase()
    .split(' ')
    .map((p, i) => (i > 0 && MINUSCULAS.has(p) ? p : p.charAt(0).toUpperCase() + p.slice(1)))
    .join(' ');
}

const PORTES = { Mi: 'Mini', P: 'Pequeno', M: 'Médio', G: 'Grande', Gi: 'Gigante' };

function separarPlanos(texto) {
  const lista = (texto || '').split('|').map((p) => p.trim()).filter(Boolean);
  // Plano principal: o primeiro que não é só reposição.
  const principal = lista.find((p) => !/reposi/i.test(p)) || lista[0] || '';
  return { lista, principal };
}

function telefone(t) {
  const d = (t || '').replace(/\D/g, '');
  if (d.length === 11) return `(${d.slice(0, 2)}) ${d.slice(2, 7)}-${d.slice(7)}`;
  if (d.length === 10) return `(${d.slice(0, 2)}) ${d.slice(2, 6)}-${d.slice(6)}`;
  return (t || '').trim();
}

// ───────────────────────── leitura das planilhas ─────────────────────────

function montarDados() {
  const animais = lerPlanilha(ARQ_ANIMAIS);
  const clientes = lerPlanilha(ARQ_CLIENTES);
  const avisos = [];

  const clientePorCd = new Map(clientes.map((c) => [c.CdCliente, c]));

  const tutores = new Map(); // CdCliente → tutor
  let pets = [];
  const extras = new Map(); // CdAnimal → dados usados só para achar duplicados

  for (const a of animais) {
    if (normalizar(a.Cliente) === 'sistemapet') continue; // cadastro de teste do sistema

    const cdCli = a.CdCliente;
    if (!tutores.has(cdCli)) {
      const c = clientePorCd.get(cdCli);
      if (!c) avisos.push(`Cliente ${cdCli} (${a.Cliente}) não está em clientes.xls — entra só com o nome.`);
      tutores.set(cdCli, {
        sistemapet_id: cdCli,
        nome: arrumarNome(c?.Nome || a.Cliente),
        telefone: telefone(c?.Telefone),
        email: (c?.Email || '').trim().toLowerCase(),
      });
    }

    const planos = separarPlanos(a.Planos);
    const cli = clientePorCd.get(cdCli);
    extras.set(a.CdAnimal, {
      nascimento: a.Nascimento || '',
      raca: normalizar(a.Raca),
      endereco: cli ? normalizar(`${cli.Endereco} ${cli.Numero}`) : '',
      telefone: (cli?.Telefone || '').replace(/\D/g, '').slice(-8),
    });
    pets.push({
      sistemapet_id: a.CdAnimal,
      tutor_sistemapet_id: cdCli,
      nome_pet: arrumarNome(a.Nome),
      raca: a.Raca || '',
      sexo: a.Sexo === 'M' ? 'Macho' : a.Sexo === 'F' ? 'Fêmea' : '',
      porte: PORTES[a.Porte] || a.Porte || '',
      castrado: a.Castrado === 'Sim',
      obs: a.Obs || '',
      plano: planos.principal,
      planos: planos.lista,
    });
  }

  // Mesmo cachorro cadastrado mais de uma vez (mesmo_pet.json).
  const mesclados = []; // { sistemapet_id, principal, nome_pet }
  const porCd = new Map(pets.map((p) => [p.sistemapet_id, p]));
  const usados = new Set();
  for (const g of lerGruposMesmoPet()) {
    const codigos = (g.codigos || []).map(String);
    const faltam = codigos.filter((c) => !porCd.has(c));
    if (faltam.length) avisos.push(`mesmo_pet.json: ${faltam.join(', ')} ("${g.pet}") não está na exportação.`);
    const membros = codigos.filter((c) => porCd.has(c) && !usados.has(c)).map((c) => porCd.get(c));
    if (membros.length < 2) continue;
    membros.forEach((m) => usados.add(m.sistemapet_id));

    const [principal, ...resto] = membros;
    principal.sistemapet_ids = membros.map((m) => m.sistemapet_id);
    principal.outros_tutores_sp = [...new Set(resto.map((r) => r.tutor_sistemapet_id))].filter(
      (t) => t !== principal.tutor_sistemapet_id
    );
    const todos = [...new Set(membros.flatMap((m) => m.planos))];
    principal.planos = todos;
    principal.plano = separarPlanos(todos.join('|')).principal;
    principal.obs = [...new Set(membros.map((m) => m.obs.trim()).filter(Boolean))].join(' / ');
    for (const r of resto) {
      mesclados.push({ sistemapet_id: r.sistemapet_id, principal: principal.sistemapet_id, nome_pet: r.nome_pet });
    }
  }
  const idsMesclados = new Set(mesclados.map((m) => m.sistemapet_id));
  pets = pets.filter((p) => !idsMesclados.has(p.sistemapet_id));

  // Sugestões: mesmo nome e algum sinal forte de ser o mesmo cachorro.
  const porNome = new Map();
  for (const p of pets) {
    const k = normalizar(p.nome_pet).split(' ')[0];
    if (!porNome.has(k)) porNome.set(k, []);
    porNome.get(k).push(p);
  }
  const nomeTutor = (p) => tutores.get(p.tutor_sistemapet_id).nome;
  for (const lista of porNome.values()) {
    for (let i = 0; i < lista.length; i++) {
      for (let j = i + 1; j < lista.length; j++) {
        const a = lista[i], b = lista[j];
        const ea = extras.get(a.sistemapet_id), eb = extras.get(b.sistemapet_id);
        const sinais = [];
        if (a.tutor_sistemapet_id === b.tutor_sistemapet_id) sinais.push('mesmo tutor');
        else {
          if (ea.endereco && ea.endereco === eb.endereco) sinais.push('mesmo endereço');
          if (ea.telefone && ea.telefone === eb.telefone) sinais.push('mesmo telefone');
        }
        if (ea.nascimento && ea.nascimento === eb.nascimento && ea.raca === eb.raca) sinais.push('mesma raça e nascimento');
        if (!sinais.length) continue;
        avisos.push(
          `Possível mesmo pet: "${a.nome_pet}" (${a.sistemapet_id}, ${nomeTutor(a)}) e "${b.nome_pet}" ` +
            `(${b.sistemapet_id}, ${nomeTutor(b)}) — ${sinais.join(', ')}. Se for, adicione em mesmo_pet.json.`
        );
      }
    }
  }

  const nomesTutor = new Map();
  for (const t of tutores.values()) {
    const k = normalizar(t.nome);
    if (nomesTutor.has(k)) {
      avisos.push(`Tutor com 2 códigos no SistemaPet: "${t.nome}" (${nomesTutor.get(k)} e ${t.sistemapet_id}).`);
    } else nomesTutor.set(k, t.sistemapet_id);
  }

  return { tutores, pets, mesclados, avisos };
}

function lerGruposMesmoPet() {
  if (!fs.existsSync(ARQ_MESMO_PET)) return [];
  return JSON.parse(fs.readFileSync(ARQ_MESMO_PET, 'utf8')).grupos || [];
}

// ───────────────────────── comparação com o Firestore ─────────────────────────

const CAMPOS_TUTOR = ['nome', 'telefone', 'email'];
const CAMPOS_PET = ['nome_pet', 'raca', 'sexo', 'porte', 'castrado', 'obs', 'plano', 'planos',
  'outros_tutores', 'sistemapet_ids'];

const igual = (a, b) => JSON.stringify(a ?? '') === JSON.stringify(b ?? '');

function diferencas(atual, novo, campos) {
  return campos.filter((c) => !igual(atual[c], novo[c]));
}

async function planejar(db, dados) {
  const tutoresSnap = await db.collection('Tutores').get();
  const petsSnap = await db.collectionGroup('Pets').get();

  // Índices do que já existe
  const tutorPorSp = new Map();
  const tutorPorNome = new Map(); // só os sem sistemapet_id (cadastrados à mão)
  for (const d of tutoresSnap.docs) {
    const t = d.data();
    if (t.sistemapet_id) tutorPorSp.set(String(t.sistemapet_id), d);
    else {
      const k = normalizar(t.nome);
      if (!tutorPorNome.has(k)) tutorPorNome.set(k, d);
    }
  }
  const petsPorTutor = new Map(); // tutorDocId → [docs]
  for (const d of petsSnap.docs) {
    const tutorRef = d.ref.parent.parent;
    if (!tutorRef || tutorRef.parent.id !== 'Tutores') continue;
    if (!petsPorTutor.has(tutorRef.id)) petsPorTutor.set(tutorRef.id, []);
    petsPorTutor.get(tutorRef.id).push(d);
  }

  const ops = []; // { tipo, ref, dados, merge }
  const resumo = { tutoresNovos: 0, tutoresVinculados: 0, tutoresAtualizados: 0,
    petsNovos: 0, petsVinculados: 0, petsAtualizados: 0, petsJuntados: 0, semMudanca: 0 };
  const detalhes = [];
  const agora = new Date();
  const tutorRefPorSp = new Map();

  for (const t of dados.tutores.values()) {
    let doc = tutorPorSp.get(t.sistemapet_id);
    if (doc) {
      const dif = diferencas(doc.data(), t, CAMPOS_TUTOR);
      if (dif.length) {
        resumo.tutoresAtualizados++;
        detalhes.push(`~ tutor ${t.nome}: ${dif.join(', ')}`);
        ops.push({ ref: doc.ref, dados: { ...t, sistemapet_atualizadoEm: agora }, merge: true });
      } else resumo.semMudanca++;
      tutorRefPorSp.set(t.sistemapet_id, doc.ref);
      continue;
    }
    doc = tutorPorNome.get(normalizar(t.nome));
    if (doc) {
      tutorPorNome.delete(normalizar(t.nome));
      resumo.tutoresVinculados++;
      detalhes.push(`= tutor ${t.nome}: vinculado ao cadastro existente`);
      ops.push({ ref: doc.ref, dados: { ...t, sistemapet_atualizadoEm: agora }, merge: true });
      tutorRefPorSp.set(t.sistemapet_id, doc.ref);
      continue;
    }
    const ref = db.collection('Tutores').doc(`sp_${t.sistemapet_id}`);
    resumo.tutoresNovos++;
    ops.push({ ref, dados: { ...t, Ativo: '1', origem: 'sistemapet', sistemapet_atualizadoEm: agora }, merge: true });
    tutorRefPorSp.set(t.sistemapet_id, ref);
  }

  const vistosSp = new Set();
  const petRefPorSp = new Map();
  for (const p of dados.pets) {
    vistosSp.add(p.sistemapet_id);
    const tutorRef = tutorRefPorSp.get(p.tutor_sistemapet_id);
    const existentes = petsPorTutor.get(tutorRef.id) || [];
    const { tutor_sistemapet_id, outros_tutores_sp, ...campos } = p;
    if (outros_tutores_sp) {
      campos.outros_tutores = outros_tutores_sp.map((sp) => {
        const t = dados.tutores.get(sp);
        return { tutorId: tutorRefPorSp.get(sp).id, nome: t.nome, telefone: t.telefone };
      });
    }

    let doc = existentes.find((d) => String(d.data().sistemapet_id || '') === p.sistemapet_id);
    if (!doc) {
      // Pet que mudou de tutor no SistemaPet: procura em todos.
      for (const lista of petsPorTutor.values()) {
        const achou = lista.find((d) => String(d.data().sistemapet_id || '') === p.sistemapet_id);
        if (achou) {
          detalhes.push(`! pet ${p.nome_pet}: está em outro tutor no app — revise manualmente`);
          doc = achou;
          break;
        }
      }
    }
    if (doc) {
      petRefPorSp.set(p.sistemapet_id, doc.ref);
      // Saiu do mesmo_pet.json: volta a ter um tutor só.
      if (!outros_tutores_sp && (doc.data().outros_tutores || []).length) {
        campos.outros_tutores = [];
        campos.sistemapet_ids = [p.sistemapet_id];
      }
      const dif = diferencas(doc.data(), campos, CAMPOS_PET);
      if (dif.length) {
        resumo.petsAtualizados++;
        detalhes.push(`~ pet ${p.nome_pet}: ${dif.join(', ')}`);
        ops.push({ ref: doc.ref, dados: { ...campos, sistemapet_atualizadoEm: agora }, merge: true });
      } else resumo.semMudanca++;
      continue;
    }

    doc = existentes.find(
      (d) => !d.data().sistemapet_id && normalizar(d.data().nome_pet) === normalizar(p.nome_pet)
    );
    if (doc) {
      resumo.petsVinculados++;
      detalhes.push(`= pet ${p.nome_pet}: vinculado ao cadastro existente`);
      // Mantém foto, alimentação e Ativo de quem já existia.
      ops.push({ ref: doc.ref, dados: { ...campos, sistemapet_atualizadoEm: agora }, merge: true });
      existentes.splice(existentes.indexOf(doc), 1);
      petRefPorSp.set(p.sistemapet_id, doc.ref);
      continue;
    }

    resumo.petsNovos++;
    const novoRef = tutorRef.collection('Pets').doc(`sp_${p.sistemapet_id}`);
    petRefPorSp.set(p.sistemapet_id, novoRef);
    ops.push({
      ref: novoRef,
      dados: { ...campos, foto: '', alimentacao: '', Ativo: '1', origem: 'sistemapet', sistemapet_atualizadoEm: agora },
      merge: true,
    });
  }

  // Cadastros repetidos do mesmo cachorro: ficam inativos e apontam para o
  // registro principal (o app esconde e não aparecem na chamada).
  const docPorSp = new Map();
  for (const lista of petsPorTutor.values()) {
    for (const d of lista) if (d.data().sistemapet_id) docPorSp.set(String(d.data().sistemapet_id), d);
  }
  for (const m of dados.mesclados || []) {
    vistosSp.add(m.sistemapet_id);
    const doc = docPorSp.get(m.sistemapet_id);
    const principalRef = petRefPorSp.get(m.principal);
    if (!doc || !principalRef) continue;
    const d = doc.data();
    if (d.mesclado_em === principalRef.path && d.Ativo === '2' && !(d.planos || []).length) {
      resumo.semMudanca++;
      continue;
    }
    resumo.petsJuntados++;
    detalhes.push(`+ pet ${m.nome_pet} (${m.sistemapet_id}): juntado com o código ${m.principal}`);
    ops.push({
      ref: doc.ref,
      dados: { Ativo: '2', plano: '', planos: [], mesclado_em: principalRef.path, sistemapet_atualizadoEm: agora },
      merge: true,
    });
  }

  // Pets do app que vieram do SistemaPet mas não estão mais na exportação.
  const sumiram = [];
  for (const lista of petsPorTutor.values()) {
    for (const d of lista) {
      const sp = d.data().sistemapet_id;
      if (sp && !vistosSp.has(String(sp)) && d.data().Ativo !== '2') sumiram.push(d.data().nome_pet);
    }
  }

  return { ops, resumo, detalhes, sumiram };
}

// ───────────────────────── execução ─────────────────────────

function perguntar(texto) {
  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  return new Promise((res) => rl.question(texto, (r) => { rl.close(); res(r); }));
}

async function main() {
  for (const f of [ARQ_ANIMAIS, ARQ_CLIENTES]) {
    if (!fs.existsSync(f)) {
      console.error(`Arquivo não encontrado: ${f}`);
      process.exit(1);
    }
  }

  const dados = montarDados();
  const comPlano = dados.pets.filter((p) => p.plano).length;
  console.log('\n📄 Planilhas do SistemaPet');
  console.log(`   ${dados.tutores.size} tutores · ${dados.pets.length} pets · ${comPlano} com plano (aparecem na chamada)`);
  if (dados.mesclados.length) console.log(`   ${dados.mesclados.length} cadastro(s) repetido(s) juntados pelo mesmo_pet.json`);

  const planos = {};
  dados.pets.forEach((p) => p.planos.forEach((pl) => (planos[pl] = (planos[pl] || 0) + 1)));
  console.log('   Planos:', Object.entries(planos).map(([k, v]) => `${k} (${v})`).join(', '));

  if (dados.avisos.length) {
    console.log(`\n⚠️  ${dados.avisos.length} aviso(s):`);
    dados.avisos.forEach((a) => console.log('   - ' + a));
  }

  if (OFFLINE) {
    console.log('\n(--offline: não consultei o Firestore.)');
    return;
  }

  if (!fs.existsSync(CHAVE)) {
    console.error(
      `\n❌ Chave de serviço não encontrada em ${CHAVE}\n` +
        '   Firebase Console → Configurações do projeto → Contas de serviço → Gerar nova chave privada.\n' +
        '   Salve como chave-servico.json nesta pasta ou use --chave <caminho>.'
    );
    process.exit(1);
  }

  const admin = require('firebase-admin');
  admin.initializeApp({ credential: admin.credential.cert(require(path.resolve(CHAVE))) });
  const db = admin.firestore();

  const plano = await planejar(db, dados);
  const r = plano.resumo;
  console.log('\n🔎 Comparação com o app');
  console.log(`   Tutores: ${r.tutoresNovos} novos · ${r.tutoresVinculados} vinculados a cadastros existentes · ${r.tutoresAtualizados} atualizados`);
  console.log(`   Pets:    ${r.petsNovos} novos · ${r.petsVinculados} vinculados a cadastros existentes · ${r.petsAtualizados} atualizados · ${r.petsJuntados} juntados (mesmo cachorro)`);
  console.log(`   Sem mudança: ${r.semMudanca}`);
  if (plano.detalhes.length) {
    console.log('\n   Detalhes:');
    plano.detalhes.slice(0, 60).forEach((d) => console.log('   ' + d));
    if (plano.detalhes.length > 60) console.log(`   … e mais ${plano.detalhes.length - 60}`);
  }
  if (plano.sumiram.length) {
    console.log(`\n   ${plano.sumiram.length} pet(s) não estão mais na exportação (nada será apagado): ${plano.sumiram.join(', ')}`);
  }

  if (!plano.ops.length) {
    console.log('\n✅ Nada para gravar — o app já está igual ao SistemaPet.');
    return;
  }
  if (!GRAVAR) {
    console.log(`\n👀 Prévia: ${plano.ops.length} gravação(ões). Para aplicar, rode de novo com --gravar`);
    return;
  }

  const resp = await perguntar(`\nGravar ${plano.ops.length} alteração(ões) no Firestore? (s/N) `);
  if (resp.trim().toLowerCase() !== 's') {
    console.log('Cancelado. Nada foi gravado.');
    return;
  }

  for (let i = 0; i < plano.ops.length; i += 400) {
    const batch = db.batch();
    plano.ops.slice(i, i + 400).forEach((op) => batch.set(op.ref, op.dados, { merge: op.merge }));
    await batch.commit();
  }
  console.log(`\n✅ Importação concluída: ${plano.ops.length} gravação(ões).`);
}

main().catch((e) => {
  console.error('\n❌ Erro:', e.message);
  process.exit(1);
});
