<div align="center">

# 🐧 linux-utils

**Mi caja de herramientas para Linux.**
Scripts chiquitos que me hacen la vida más fácil en mi Fedora.

![Fedora](https://img.shields.io/badge/Fedora-51A2DA?style=for-the-badge&logo=fedora&logoColor=white)
![Bash](https://img.shields.io/badge/Bash-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white)
[![CI](https://github.com/wasureto/linux-utils/actions/workflows/ci.yml/badge.svg)](https://github.com/wasureto/linux-utils/actions/workflows/ci.yml)

</div>

---

> 📌 Este es un repo **personal**: son cosas que uso yo en mi Fedora y las dejo aquí por si a alguien más le sirven. Cada utilidad vive en su propia carpeta con su propio README.

## 🧰 Utilidades

| Utilidad | Qué hace | Estado |
|---|---|---|
| 🤖 [`claude-fedora`](claude-fedora/) | Instala y actualiza **Claude Desktop** en Fedora, sin sudo y verificando la firma de Anthropic | ✅ en uso |

*Aquí irán las demás conforme las vaya haciendo.*

## 🚀 Usarlas

```bash
git clone https://github.com/wasureto/linux-utils.git
cd linux-utils/claude-fedora
./claude-fedora.sh ver
```

Antes de correr cualquier script de internet, léelo. Estos son cortos y están comentados. 😉

## 📁 Cómo está organizado

```text
linux-utils/
├── claude-fedora/          # una carpeta por utilidad
│   ├── claude-fedora.sh    # el script
│   ├── README.md           # cómo se usa y cómo funciona
│   └── tests/prueba.sh     # pruebas que no tocan tu sistema
├── .github/workflows/      # CI: shellcheck + pruebas
└── README.md
```

## 🧪 Pruebas

Cada utilidad trae sus pruebas dentro de su carpeta, y GitHub las corre en cada push junto con [ShellCheck](https://www.shellcheck.net/). Para correrlas en local:

```bash
bash claude-fedora/tests/prueba.sh
```

## ➕ Para agregar una utilidad nueva

1. Una carpeta con el nombre de la utilidad.
2. El script, con un comentario arriba que diga qué hace y cómo se usa.
3. Su `README.md` y sus pruebas en `tests/`.
4. Una fila en la tabla de arriba y una línea en `.github/workflows/ci.yml`.

## ⚠️ Aviso

Esto es un proyecto personal y **no está afiliado a Anthropic** ni a ninguna otra empresa mencionada. Los scripts se dan tal cual, sin garantía. Úsalos bajo tu propio riesgo.
