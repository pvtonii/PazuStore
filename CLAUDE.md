# PazuStore — Contexto para Claude

## O que é este projeto

PWA (Progressive Web App) single-file para gestão de um brechó/revenda. Toda a lógica, estilos e markup vivem em `index.html`. Não há bundler, npm, servidor local nem processo de build.

## Arquitetura

```
index.html        ← aplicação inteira (HTML + CSS inline + JS inline)
icons/            ← ícones PWA (apple-touch-icon, favicon)
supabase/         ← SQL do login: auth.sql (adiciona) e auth-close.sql (fecha o acesso antigo); taxes.sql (milhas, taxa e frete)
CLAUDE.md         ← este arquivo
README.md         ← documentação pública
```

## Stack

- **Frontend**: HTML/CSS/JS vanilla, sem frameworks
- **Backend**: [Supabase](https://supabase.com) (PostgreSQL + PostgREST)
  - URL e publishable key fixas no código; sozinhas não leem nem gravam nada. O acesso vem do login
  - Sync bidirecional manual — usuário puxa com botão de refresh
- **Persistência offline**: `localStorage` com chave `gigi_shop_v3`
- **PWA**: `apple-mobile-web-app-capable`, touch icons — sem service worker, sem manifest.json

## Estado global

```js
let S = {
  inventario: [],   // itens comprados (chave: sku)
  listagem:   [],   // anúncios em plataformas (chave: id)
  gastos:     [],   // custos fixos e compras de insumos (chave: id)
  insumos:    [],   // embalagens/materiais consumíveis (chave: id)
  lotes:      [],   // compras em lote: valorTotal ÷ qtdPecas = custo fixo por peça (chave: id)
  milhas:     [],   // viagens da loja, para o imposto (chave: id)
  config: { categorias, locaisCompra, estadosCompra, statusVenda, plataformas, formasPgto, statusItem, impostos, recorrentes }
}
```

Estado lido do localStorage na inicialização, sobrescrito pelo Supabase após sync.

## Login e acesso

- E-mail e senha pelo Supabase Auth, via `fetch` direto (sem supabase-js). Sessão em `localStorage` (`pazu_auth`)
- Só contas listadas em `public.members` acessam os dados, todas com acesso total. Conta fora da lista e quem não tem login: nada
- Contas são criadas à mão no painel do Supabase; o cadastro público fica desligado. Nunca commitar e-mail real nem a `service_role`
- Toda chamada de dados passa por `sbFetch()`, que renova o acesso antes de vencer. Sem linha em `members` o banco devolve vazio, sem erro: por isso o sync confere `members` antes de gravar o cache
- `endSession()` apaga sessão e dados do aparelho; "Trocar a senha" e "Sair" ficam em Configurações. Não há "Esqueci a senha"
- **Tabela nova nasce fechada**: precisa de `grant` para `authenticated` e da policy `members only` (copiar de `supabase/auth.sql`)

## Tabelas Supabase

| Tabela | Chave | Notas |
|---|---|---|
| `inventario` | `sku` (GP-XXXX) | Itens comprados |
| `listagem` | `id` (L-timestamp) | Anúncios por plataforma |
| `gastos` | `id` (G-timestamp) | Custos fixos e insumos |
| `insumos` | `id` (I-timestamp) | Materiais/embalagens consumíveis |
| `lotes` | `id` (LT-timestamp) | Compras em lote; peças ligadas via `inventario.loteId` |
| `milhas` | `id` (M-timestamp) | Viagens da loja: data, motivo, milhas |
| `members` | `auth_id` | Quem pode entrar (`pv`, `gigi`); só leitura da própria linha |
| `config` | `chave` | Pares chave-valor JSON (listas configuráveis) |

## Funcionalidades principais

- **Dashboard**: ano corrente (`renderAnoAtual`) ou Lifetime (tudo desde o início: métricas, estimativa, top 5, relatório semanal/mensal)
- **Anos anteriores** (menu Mais, `renderAnos`/`renderAno`, para o imposto de renda): o ano entra ali sozinho na virada. As contas por ano vêm todas de `contaAno`: tudo calculado pelas datas, nada gravado. O custo da peça entra no ano da VENDA; gastos, no ano da data deles; peça não vendida passa para o ano seguinte. Tem que fechar sempre: veio + comprado − vendido = fica. "Lucro do ano" desconta só o custo do que vendeu; "Lucro real" desconta toda a mercadoria comprada no período, e a soma dos anos tem que dar o do Lifetime
- **Inventário**: CRUD de itens comprados, filtros por status/categoria/sexo, ordenação, badge de retornável
- **Listagem**: anúncios em eBay/Marketplace/Depop/Vinted, rastreio de envio (USPS/UPS/FedEx/DHL)
- **Lotes** (menu Mais): compra de N peças por um valor total; custo por peça fixo (total ÷ qtd), peça não lançada (defeito/uso próprio) só deixa o lote incompleto. Editar o lote regrava `valorPago` das peças via PATCH. No Dashboard, o lote entra no custo de mercadoria pelo valorTotal inteiro desde a criação
- **Calendário** (menu Mais): vendas por dia; a barra no topo mostra as peças compradas naquele mês (por `pecasPorAno`, lote pela data do lote) e quantas delas já foram vendidas, em qualquer mês; o toque abre a lista (em estoque primeiro, vendidas apagadas no fim)
- **Taxes** (menu Mais, `renderTaxes`/`contaTaxes`; abre na lista de anos, `taxAno` null): estimativa do imposto que a loja acrescenta (conta da casa com e sem o lucro da loja). Parte do "Lucro do ano" de `contaAno` menos as milhas e o lucro das peças pessoais (`localCompra` "Próprio", `taxPagaImposto`; exceções em `config.impostos.proprio`). O total de taxa/frete por plataforma (`impostos.anos[ano].taxas`) vale no lugar da soma das vendas. `valorVendido` é o que CAIU na conta; `listagem.taxa`/`frete` são o que a plataforma descontou antes, só somam no gross e nunca mexem no lucro (null = não lançado). Números da lei por ano em `TAX_REGRAS` (somar o ano novo quando sair); renda, situação, ajustes e plataforma→pessoa ficam em `config.impostos`, no banco: **nunca colocar renda real no código**
- **Gastos**: custos fixos únicos + insumos com controle de estoque e média ponderada de custo. Gasto que repete todo mês fica em `config.recorrentes` e é lançado por `lancarRecorrentes()` depois de um sync que deu certo, com id `G-<regra>-AAAA-MM` (dois aparelhos não duplicam)
- **Relatórios**: performance, padrões por categoria/sexo/plataforma/local, sazonalidade, retornáveis
- **Config**: listas configuráveis sincronizadas com Supabase

## Padrões de código

- Funções de render retornam HTML string e são atribuídas a `innerHTML`
- IDs de elementos do DOM são criados dinamicamente — não existem no HTML base
- `cm()` fecha qualquer modal limpando `innerHTML` do `#mc`
- Botão "Fechar" e toque fora chamam `fecharModal()`, que pergunta antes de descartar o que foi alterado; `cm()` direto só depois de salvar
- `render()` redesenha a aba ativa completa
- Funções `open*Modal()` recebem objeto ou nada (novo item)
- Sync Supabase: `sbGet/sbUpsert/sbPatch/sbDelete` → PostgREST via `sbFetch`. `sbGet` pagina de 1.000 em 1.000: o `order` tem que terminar na chave da tabela

- **Gravar é sempre pela fila** (`pushUpsert/pushPatch/pushDelete/pushConfig` → `push` → `FILA`, em `localStorage` `pazu_fila`): enfileira na hora e só sai quando o servidor confirma. Mudar `S`, enfileirar tudo e fechar o modal **antes** do primeiro `await`; avisar com `avisar(res, msg)`, que só diz "salvo" se foi confirmado
- O sync sobe a fila antes de ler e refaz a leitura se algo foi gravado no meio
- Peça nova entra por `insert` (não upsert): SKU já usado por outro aparelho passa pro próximo livre (`criarPeca`/`trocarSku`)

- Dentro de `render()`, buscar por SKU com `invDe/lstDe/vendaDe` (índice), nunca `S.inventario.find` por linha: são 1.500+ peças
- Inventário e Listagem usam `listaLonga()`: 80 linhas por vez conforme a rolagem; o render com os mesmos filtros mantém o que já estava desenhado
- `<select>` de lista configurável usa `opcoes()`; "hoje" é `hojeISO()`, nunca `toISOString()`. Data na tela é sempre `fd(iso)` (25/12/26); no estado e no banco fica AAAA-MM-DD
- Embalagem de uma venda guarda `custoUnit` (preço do dia) e `baixado` (o que saiu do estoque): não recalcular na edição

- **Publicar exige subir `APP_VERSION`** (só número, nesse formato exato): `checarVersao()` lê esse valor no `index.html` do ar e, se for maior, obriga quem está com o app aberto a atualizar

- `overscroll-behavior-y:none` só no `html`, nunca no `body` (trava o mouse/trackpad)
- `:hover` só dentro de `@media(hover:hover)`: no iPhone o toque deixa a cor presa. Resposta ao toque é `:active`
- Ícone é sempre `ico('nome', tamanho)` (traço, cor do texto), nunca emoji. Status de peça/anúncio é `etq()` (etiqueta). Cores só pelas variáveis do `:root` (os nomes `--pink-*` são históricos: hoje são o verde da marca)

## Convenções de ID

- SKU inventário: `GP-0001`, `GP-0002`...
- ID listagem: `L-<timestamp>`
- ID gasto: `G-<timestamp>`
- ID insumo: `I-<timestamp>`
- ID lote: `LT-<timestamp>`
- ID viagem: `M-<timestamp>`

## Como testar

Abrir `index.html` no browser e entrar com e-mail e senha.
Sem build, sem `npm install`, sem servidor necessário.

## Versão atual

`APP_VERSION = '78'` (definido no JS, exibido em Configurações)
