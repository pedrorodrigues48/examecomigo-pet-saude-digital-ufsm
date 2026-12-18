"""API do ExameComigo: lê o laudo em PDF e devolve os exames encontrados."""

import logging
import os
import re
import sys

import pymupdf
from fastapi import FastAPI, File, Header, HTTPException, Request, UploadFile
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from _extrator import extrair_exames, extrair_id_paciente, linhas_do_pdf  # noqa: E402
from _conta import exige_login, router as rotas_da_conta  # noqa: E402

# A Vercel recusa corpos acima de 4,5 MB antes de chegar aqui; 4 MB deixa folga para o multipart.
TAMANHO_MAXIMO = 4 * 1024 * 1024  # 4 MB
PAGINAS_MAXIMAS = 30

log = logging.getLogger("medcloud")

app = FastAPI(title="ExameComigo API", docs_url=None, redoc_url=None, openapi_url=None)
# Conta do paciente, caixa de exames, compartilhamento com o médico e limpeza (_conta.py).
app.include_router(rotas_da_conta)


@app.exception_handler(RequestValidationError)
async def pedido_invalido(request: Request, erro: RequestValidationError):
    """Corpo fora do formato: resposta curta em português, sem ecoar o que foi enviado."""
    return JSONResponse(status_code=422, content={"detail": "Pedido inválido."})

# O portal chama a API no mesmo endereço, então CORS fica fechado por padrão.
# Para liberar outro site, defina CORS_ORIGINS="https://a.com,https://b.com".
_origens = [o.strip() for o in os.environ.get("CORS_ORIGINS", "").split(",") if o.strip()]
if _origens:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=_origens,
        allow_credentials=False,
        allow_methods=["POST"],
        allow_headers=["*"],
    )


@app.middleware("http")
async def recusar_corpo_grande(request: Request, call_next):
    """Recusa cedo um envio grande demais, antes de ler o corpo inteiro."""
    tamanho = request.headers.get("content-length", "")
    if tamanho.isdigit() and int(tamanho) > TAMANHO_MAXIMO + 64 * 1024:
        return JSONResponse(status_code=413, content={"detail": "O PDF passa do limite de 4 MB."})
    return await call_next(request)


def _acesso_pacs(texto: str) -> dict | None:
    """Indica que o laudo traz acesso a um visualizador de imagem (PACS).

    Usuário e senha NÃO são devolvidos: ficam só no PDF, que o paciente já tem.
    Devolve só o endereço do visualizador, quando aparece no texto.
    """
    # Palavra inteira e com ":" ou "-": "Pinheiro" ou "Protocolo de coleta" não contam.
    usuario = re.search(
        r"\b(?:Usu[aá]rio|Login|Accession(?: Number)?|Protocolo)\s*[:\-]\s*([\w\d]+)", texto, re.IGNORECASE
    )
    senha = re.search(r"\b(?:Senha|Password|Pin)\s*[:\-]\s*([\w\d@#$%&*!]+)", texto, re.IGNORECASE)
    if not (usuario and senha):
        return None
    url = re.search(r"https://[\w\-\.]+(?:/[\w\-\./?%&=]*)?", texto)
    return {
        "nome": "Acesso PACS",
        "valor": "Login e senha no PDF",
        "uni": "",
        "tipo": "pacs",
        "url": url.group(0) if url else "",
    }


@app.post("/api/parse-pdf")
@app.post("/api/process-pdf")
def process_pdf(file: UploadFile = File(...), authorization: str | None = Header(None)):
    # Função comum (não async): o FastAPI roda em outra thread e a leitura do PDF não trava o servidor.
    # Só para quem está logado (laboratório ou paciente): ler PDF gasta CPU da função na Vercel.
    exige_login(authorization)
    conteudo = file.file.read(TAMANHO_MAXIMO + 1)
    if len(conteudo) > TAMANHO_MAXIMO:
        raise HTTPException(status_code=413, detail="O PDF passa do limite de 4 MB.")
    if not conteudo.startswith(b"%PDF-"):
        raise HTTPException(status_code=415, detail="O arquivo enviado não é um PDF.")

    try:
        with pymupdf.open(stream=conteudo, filetype="pdf") as documento:
            if documento.page_count > PAGINAS_MAXIMAS:
                raise HTTPException(status_code=413, detail=f"O PDF tem mais de {PAGINAS_MAXIMAS} páginas.")
            linhas = linhas_do_pdf(documento)
    except HTTPException:
        raise
    except Exception:
        # O detalhe do erro fica só no log do servidor, nunca vai para o usuário.
        log.exception("Falha ao abrir o PDF")
        raise HTTPException(status_code=422, detail="Não foi possível ler este PDF.") from None

    dados = extrair_exames(linhas)
    pacs = _acesso_pacs("\n".join(linhas))
    if pacs:
        dados.append(pacs)

    return {
        "dadosClinicos": dados,
        "patientId": extrair_id_paciente(linhas),
        # PDF escaneado (só imagem) não tem texto para ler.
        "semTexto": not any(linha.strip() for linha in linhas),
    }
