#!/usr/bin/env node
/**
 * Fotos dos pets: casa cada pasta de FOTOS/ ("AMORA BORDECOLI - QUELI") com um
 * pet do app, reduz a imagem e sobe para o Cloudinary, gravando a URL em `foto`.
 *
 *   node fotos.js                 → só o relatório de quem é quem (não grava)
 *   node fotos.js --gravar        → reduz, sobe e grava as fotos dos casos certos
 *
 * fotos_vinculos.json resolve os casos que o nome da pasta não decide:
 *   { "NOME DA PASTA": "sp_405110" }   (id do pet no app)
 *   { "NOME DA PASTA": "ignorar" }
 */

const fs = require('fs');
const path = require('path');
const readline = require('readline');

const args = process.argv.slice(2);
const opt = (n, p) => {
  const i = args.indexOf(`--${n}`);
  return i >= 0 && args[i + 1] && !args[i + 1].startsWith('--') ? args[i + 1] : p;
};
const GRAVAR = args.includes('--gravar');
const PASTA = opt('pasta', path.join(__dirname, '../../FOTOS'));
const ARQ_VINCULOS = path.join(__dirname, 'fotos_vinculos.json');
const CLOUD = 'da0v9stin';
const PRESET = 'casapetzen-app';
const LADO = 800; // maior lado da foto reduzida, em px

function acharChave() {
  const local = path.join(__dirname, 'chave-servico.json');
  if (fs.existsSync(local)) return local;
  const pasta = path.join(__dirname, '../../Key');
  const arq = fs.existsSync(pasta) && fs.readdirSync(pasta).find((f) => /adminsdk.*\.json$/i.test(f));
  return arq ? path.join(pasta, arq) : local;
}

const normalizar = (s) =>
  (s || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9 ]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

function levenshtein(a, b) {
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i, ...Array(b.length).fill(0)]);
  for (let j = 1; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++)
    for (let j = 1; j <= b.length; j++)
      d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  return d[a.length][b.length];
}
const sim = (a, b) => (!a || !b ? 0 : 1 - levenshtein(a, b) / Math.max(a.length, b.length));
const melhor = (w, lista) => lista.reduce((m, x) => Math.max(m, sim(w, x)), 0);

// Palavras da pasta que descrevem a raça (com os erros de digitação comuns).
const RACAS = {
  golden: ['golden', 'gldene', 'gldn', 'goden', 'gilden'],
  labrador: ['labrador', 'labradora'],
  'border collie': ['bordecoli', 'bordecolia', 'bordecolie', 'border', 'borer', 'collie', 'coller', 'cole'],
  'shih tzu': ['shitzu', 'shih', 'tzu', 'shin'],
  dachshund: ['dachshund', 'dachshun', 'dacjshund', 'dachhund', 'teckel'],
  lhasa: ['lhasa'],
  srd: ['sem', 'raca', 'rca', 'semraca'],
  yorkshire: ['yorkshire'],
  beagle: ['beagle'],
  pastor: ['pastor'],
  cavalier: ['cavalier'],
  'bull terrier': ['bull', 'terrier', 'terer'],
  dalmata: ['dalmata', 'dalmatara'],
  husky: ['husky'],
  boston: ['boston'],
  cocker: ['cokkie', 'cooker', 'cocker'],
  'jack russel': ['jack', 'russel'],
  chow: ['chow'],
  'cane corso': ['cani', 'corso'],
  'west highland': ['west', 'higland', 'whest'],
};
const RACA_DA_PALAVRA = new Map();
for (const [r, ps] of Object.entries(RACAS)) ps.forEach((p) => RACA_DA_PALAVRA.set(p, r));
const PALAVRAS_RUIDO = new Set(['do', 'da', 'de', 'mae', 'pai', 'trio', 'branca', 'branco', 'branquinho',
  'brancquinho', 'enroladinho']);

function racaDoPet(raca) {
  const r = normalizar(raca);
  if (!r || /srd|rsd|sem raca|vira/.test(r)) return 'srd';
  for (const k of Object.keys(RACAS)) if (r.includes(k.split(' ')[0])) return k;
  if (r.includes('lhasa')) return 'lhasa';
  if (r.includes('shih') || r.includes('shitzu')) return 'shih tzu';
  if (r.includes('teckel')) return 'dachshund';
  if (r.includes('spaniel') && r.includes('cocker')) return 'cocker';
  return r;
}

/** Pontua cada pet para uma pasta. */
function candidatos(pasta, pets) {
  const palavras = normalizar(pasta).split(' ').filter(Boolean);
  const racasPasta = new Set(palavras.map((p) => RACA_DA_PALAVRA.get(p)).filter(Boolean));
  const resultado = [];
  for (const pet of pets) {
    const nomePet = normalizar(pet.nome_pet).split(' ');
    // O nome do pet vem no começo da pasta (1 ou 2 palavras).
    const simNome = Math.max(
      sim(palavras[0], nomePet[0]),
      nomePet.length > 1 ? sim(palavras.slice(0, 2).join(' '), nomePet.slice(0, 2).join(' ')) : 0
    );
    if (simNome < 0.75) continue;
    const usadas = new Set(nomePet.length > 1 && sim(palavras[1], nomePet[1]) > 0.8 ? [0, 1] : [0]);

    // Tutor: alguma palavra da pasta (fora o nome e a raça) bate com o nome de algum tutor.
    const resto = palavras.filter((p, i) => !usadas.has(i) && !RACA_DA_PALAVRA.has(p) && !PALAVRAS_RUIDO.has(p) && p.length >= 3);
    let simTutor = 0;
    for (const t of pet.tutores) {
      const partes = normalizar(t).split(' ').filter((p) => p.length >= 3);
      for (const w of resto) simTutor = Math.max(simTutor, melhor(w, partes));
    }
    const racaPet = racaDoPet(pet.raca);
    const bateRaca = racasPasta.size ? racasPasta.has(racaPet) : null;

    let score = simNome;
    if (simTutor >= 0.8) score += 1;
    if (bateRaca === true) score += 0.5;
    if (bateRaca === false) score -= 0.3;
    resultado.push({ pet, simNome, simTutor, bateRaca, score });
  }
  return resultado.sort((a, b) => b.score - a.score);
}

async function carregarPets(db) {
  const [ts, ps] = await Promise.all([db.collection('Tutores').get(), db.collectionGroup('Pets').get()]);
  const tutores = new Map(ts.docs.map((d) => [d.id, d.data()]));
  const pets = [];
  for (const d of ps.docs) {
    const tutorRef = d.ref.parent.parent;
    if (!tutorRef || tutorRef.parent.id !== 'Tutores') continue;
    const p = d.data();
    if (p.mesclado_em) continue;
    const tutor = tutores.get(tutorRef.id);
    const nomes = [tutor?.nome || '', ...(p.outros_tutores || []).map((o) => o.nome || '')].filter(Boolean);
    pets.push({ id: d.id, ref: d.ref, nome_pet: p.nome_pet || '', raca: p.raca || '', foto: p.foto || '',
      plano: p.plano || '', tutores: nomes, ativo: p.Ativo !== '2' });
  }
  return pets;
}

function decidir(pastas, pets, vinculos) {
  const porId = new Map(pets.map((p) => [p.id, p]));
  const certos = [], duvidas = [], semFoto = [], usados = new Map();
  for (const pasta of pastas) {
    const arquivos = fs.readdirSync(path.join(PASTA, pasta)).filter((f) => /\.(jpe?g|png|webp|heic)$/i.test(f));
    if (!arquivos.length) { semFoto.push(pasta); continue; }
    const arquivo = path.join(PASTA, pasta, arquivos[0]);
    const manual = vinculos[pasta];
    if (manual === 'ignorar') continue;
    if (manual) {
      const pet = porId.get(manual);
      if (pet) { certos.push({ pasta, arquivo, pet, como: 'manual' }); continue; }
    }
    const c = candidatos(pasta, pets);
    const top = c[0];
    const segundo = c[1];
    const folga = top && (!segundo || top.score - segundo.score >= 0.5);
    // Certo: nome bate e (tutor bate, ou é o único pet com esse nome e a raça não contradiz).
    if (top && folga && (top.simTutor >= 0.8 || (c.length === 1 && top.bateRaca !== false))) {
      certos.push({ pasta, arquivo, pet: top.pet, como: top.simTutor >= 0.8 ? 'tutor' : 'nome único' });
    } else {
      duvidas.push({ pasta, arquivo, opcoes: c.slice(0, 4) });
    }
  }
  for (const x of certos) {
    if (usados.has(x.pet.id)) x.repetido = usados.get(x.pet.id);
    else usados.set(x.pet.id, x.pasta);
  }
  return { certos, duvidas, semFoto };
}

const descrever = (p) => `${p.nome_pet} · ${p.raca || 'sem raça'} · ${p.tutores.join(' e ')}${p.plano ? ' · ' + p.plano : ''} [${p.id}]`;

async function reduzir(arquivo) {
  const sharp = require('sharp');
  return sharp(arquivo).rotate().resize(LADO, LADO, { fit: 'inside', withoutEnlargement: true })
    .jpeg({ quality: 78, mozjpeg: true }).toBuffer();
}

async function subir(buffer, nome) {
  const form = new FormData();
  form.append('file', new Blob([buffer], { type: 'image/jpeg' }), `${nome}.jpg`);
  form.append('upload_preset', PRESET);
  form.append('folder', 'pets');
  const r = await fetch(`https://api.cloudinary.com/v1_1/${CLOUD}/image/upload`, { method: 'POST', body: form });
  const j = await r.json();
  if (!r.ok) throw new Error(j.error?.message || r.statusText);
  return j.secure_url;
}

async function main() {
  const admin = require('firebase-admin');
  admin.initializeApp({ credential: admin.credential.cert(require(path.resolve(acharChave()))) });
  const db = admin.firestore();
  const pets = await carregarPets(db);
  const vinculos = fs.existsSync(ARQ_VINCULOS) ? JSON.parse(fs.readFileSync(ARQ_VINCULOS, 'utf8')) : {};
  const pastas = fs.readdirSync(PASTA, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name).sort();
  const { certos, duvidas, semFoto } = decidir(pastas, pets, vinculos);

  console.log(`\n📷 ${pastas.length} pastas · ${certos.length} identificadas · ${duvidas.length} com dúvida · ${semFoto.length} vazias\n`);
  console.log('✅ Identificadas:');
  for (const x of certos) {
    console.log(`   ${x.pasta.padEnd(42)} → ${descrever(x.pet)} (${x.como})${x.repetido ? `  ⚠ mesma do "${x.repetido}"` : ''}${x.pet.foto ? '  (já tinha foto)' : ''}`);
  }
  if (duvidas.length) {
    console.log('\n❓ Com dúvida:');
    for (const d of duvidas) {
      console.log(`   ${d.pasta}`);
      if (!d.opcoes.length) console.log('      (nenhum pet com esse nome)');
      d.opcoes.forEach((o) => console.log(`      ${o.score.toFixed(2)}  ${descrever(o.pet)}`));
    }
  }
  if (semFoto.length) console.log('\n📂 Pastas vazias: ' + semFoto.join(' | '));

  const aGravar = certos.filter((x) => !x.repetido);
  if (!GRAVAR) {
    console.log(`\n👀 Prévia: ${aGravar.length} foto(s) seriam enviadas. Para aplicar: --gravar`);
    return;
  }
  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  const resp = await new Promise((r) => rl.question(`\nReduzir e enviar ${aGravar.length} foto(s)? (s/N) `, (a) => { rl.close(); r(a); }));
  if (resp.trim().toLowerCase() !== 's') return console.log('Cancelado.');

  let antes = 0, depois = 0, ok = 0;
  for (const x of aGravar) {
    try {
      const buf = await reduzir(x.arquivo);
      antes += fs.statSync(x.arquivo).size;
      depois += buf.length;
      const url = await subir(buf, x.pet.id);
      await x.pet.ref.set({ foto: url, foto_origem: 'pasta FOTOS', foto_atualizadaEm: new Date() }, { merge: true });
      ok++;
      console.log(`   ✓ ${x.pet.nome_pet} (${Math.round(buf.length / 1024)} KB)`);
    } catch (e) {
      console.log(`   ✗ ${x.pasta}: ${e.message}`);
    }
  }
  console.log(`\n✅ ${ok} foto(s) enviadas · ${(antes / 1048576).toFixed(1)} MB → ${(depois / 1048576).toFixed(1)} MB`);
}

main().catch((e) => { console.error('❌', e.message); process.exit(1); });
