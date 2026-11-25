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
  Pets/{id}             nome_pet, foto (URL Cloudinary), plano, alimentacao (1-4), Ativo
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

## Desenvolvimento

```bash
flutter pub get
flutter test      # testes do interpretador de voz
flutter run
```
