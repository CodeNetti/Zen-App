# CasaPetZen

App interno da creche: cadastro de tutores e pets e **chamada diária** (check-in, refeições e check-out) por botões grandes ou por voz. Substitui a chamada em papel e deixa os dados prontos para integrar com o outro sistema de gerenciamento.

## Telas

| Quem | Tela inicial | O que faz |
|---|---|---|
| Admin (`Nivel` = `"1"`) | Painel Admin | Métricas do dia, chamada, cadastro, listagem e atividade em tempo real |
| Funcionário (`Nivel` = `"2"`) | Chamada do dia | Check-in, refeições e check-out |

**Chamada do dia**: um card por pet ativo com o botão **Chegou**. Tocar no card abre os botões de refeição (Comeu / Parcial / Não comeu) e **Saiu**. O **microfone** aceita frases como:

- "Ragnar chegou" / "Ragnar entrou"
- "Thor comeu" · "Thor comeu metade do almoço" · "Mel não comeu a janta"
- "Mel saiu" / "Mel foi embora"
- "Thor da Rosângela chegou" (desempata pets com o mesmo nome)

Toda ação mostra **DESFAZER** por alguns segundos. O admin pode copiar a chamada do dia em CSV (ícone na barra).

## Dados (Firestore)

```
Usuarios/{uid}          Nome, Nivel ("1" admin | "2" funcionário), Ativo ("1" | "2")
Tutores/{id}            nome, Ativo
  Pets/{id}             nome_pet, foto (URL Cloudinary), plano, alimentacao (1-4), Ativo,
                        outros_tutores [{tutorId, nome, telefone}] (mesmo pet de um casal),
                        mesclado_em (cadastro repetido que foi juntado a outro; fica oculto)
Estadias/{data}_{tutorId}_{petId}
                        data (2026-11-25), petPath, nomePet, nomeTutor, plano, alimentacao,
                        status (presente | saiu), entrada, saida,
                        almoco / janta (1 Comeu | 2 Não comeu | 3 Parcial),
                        registradoPor, atualizadoPor, atualizadoEm, ultimaAcao
```

Cada dia de cada pet é um documento em `Estadias`, então a chamada fica com histórico.

## Configuração (uma vez)

O login agora usa **Firebase Authentication**. A coleção antiga `Login` (com senha em texto) não é mais usada.

1. **Ativar o login**: Firebase Console → Authentication → Sign-in method → **E-mail/senha** → Ativar.
2. **Criar cada usuário**: Authentication → Users → Add user.
   - E-mail: `<login>@casapetzen.app` (ex.: quem entra como `ana` vira `ana@casapetzen.app`)
   - Senha: no mínimo 6 caracteres
   - Copie o **User UID** gerado.
3. **Criar o perfil**: Firestore → coleção `Usuarios` → documento com ID = **User UID**:
   - `Nome` (string): `Ana`
   - `Nivel` (string): `1` para admin, `2` para funcionário
   - `Ativo` (string): `1`
4. **Publicar as regras**: cole `firestore.rules` em Firestore → Regras, ou rode `firebase deploy --only firestore:rules`.
5. Depois de migrar todo mundo, **apague a coleção `Login`**.

## Importar do SistemaPet

O SistemaPet não tem API. A base vem das exportações **animais.xls** e **clientes.xls**, salvas em `docs/`. Essa pasta está no `.gitignore` porque os arquivos têm dados pessoais.

```bash
cd tools/importar_sistemapet
npm install                 # só na primeira vez
npm run offline             # lê as planilhas e mostra o relatório (não precisa de chave)
npm run previa              # compara com o app e mostra o que mudaria
npm run gravar              # grava (pede confirmação)
```

- **Chave de serviço:** Firebase Console → Configurações do projeto → Contas de serviço → *Gerar nova chave privada*. Salve como `tools/importar_sistemapet/chave-servico.json`. Ela está no `.gitignore`; **nunca commite**.
- O vínculo é pelo código do SistemaPet (`sistemapet_id`). Rodar de novo **atualiza** em vez de duplicar. Cadastros feitos à mão no app são vinculados pelo nome.
- Do cliente entram só **nome, telefone e e-mail**. CPF, RG e endereço ficam de fora.
- A importação nunca sobrescreve foto, alimentação nem o "ativo" de quem já existe, e nunca apaga nada.
- **Mesmo cachorro cadastrado duas vezes** (ex.: um casal, cada um com o pet no seu nome): liste os códigos (CdAnimal) em `tools/importar_sistemapet/mesmo_pet.json`. O primeiro código vira o registro do app e mostra os dois tutores ("Ana e Rodrigo"). Os outros ficam ocultos. O relatório **sugere** novos casos: mesmo nome com mesmo tutor, mesmo endereço, mesmo telefone ou mesma raça e nascimento.
- O SistemaPet é a fonte dos **planos**. Pets com plano aparecem na chamada do dia; os demais entram pela busca ou pelo microfone.

## Fotos dos pets

As fotos ficam no **Cloudinary**, e o cadastro do pet guarda só o link em `foto`. Para enviar várias de uma vez:

1. Coloque uma pasta por pet dentro de `FOTOS/`, na raiz do projeto, com o nome no formato `PET RAÇA - TUTOR` (ex.: `AMORA BORDECOLI - QUELI`). A pasta `FOTOS/` está no `.gitignore`.
2. Na pasta do importador:

```bash
cd tools/importar_sistemapet
node fotos.js            # relatório de quem é quem (não grava)
node fotos.js --gravar   # reduz para no máximo 800px, envia e grava o link
```

O script casa cada pasta com um pet pelo nome, pela raça e pelo tutor. O que ele não conseguir decidir aparece como dúvida: resolva em `fotos_vinculos.json` (`"NOME DA PASTA": "id do pet"` ou `"ignorar"`). Também dá para usar outra pasta com `--pasta <caminho>`.

As fotos originais da primeira carga estão em `DocumentosCasaPetZen_FOTOS`.

Pelo app, o admin troca a foto de um pet em **Pets e Tutores → pet → Trocar foto** (câmera ou galeria). A foto é reduzida no celular e o link é gravado na hora. O importador nunca sobrescreve `foto`.

## Gerar os instaláveis (Android e iPhone)

O GitHub Actions compila os dois na nuvem, num Mac, sem precisar de Mac em casa (`.github/workflows/build.yml`). Ao enviar uma tag de versão, ele publica os arquivos em **Releases**:

```bash
# suba a versão em pubspec.yaml (ex.: 1.1.0+2) e depois:
git tag v1.1.0
git push origin v1.1.0
```

- **Android:** baixe o `.apk` no celular e instale. É preciso permitir "instalar apps desconhecidos".
- **iPhone:** o `.ipa` sai sem assinatura. Instale pelo **Sideloadly** no Windows, com o iPhone no cabo e um Apple ID. Com um Apple ID grátis, o app vale 7 dias e precisa ser reinstalado depois. Também é preciso ativar o Modo Desenvolvedor no iPhone. Com a conta Apple Developer (US$ 99/ano), o caminho é o TestFlight.
- O iPhone não roda build de debug sem um Mac conectado, por isso os instaláveis são de release.

## Desenvolvimento

```bash
flutter pub get
flutter test      # testes do interpretador de voz
flutter run
```
