# Taller Cloud · Salesianos Pizarrales

Matrícula online para el centro, desplegada en AWS **como en una empresa de verdad**. Dos microservicios independientes: **alta** (pedir matrícula; secretaría acepta o rechaza) y **consulta** (ver el estado). Si uno falla, el otro sigue funcionando.

- Toda la infraestructura escrita en **Terraform**. Nada se toca a mano.
- Tres entornos: **dev → pre → pro**.
- Despliegue con **GitHub Actions** y **aprobación obligatoria antes de pro**.
- **Monitorización**: panel de CloudWatch y alarma por correo si algo falla.

## Arquitectura

```
                         ┌─ /      ──► S3 privado (la web)
Navegador ──HTTPS──► CloudFront
                         └─ /api/* ──► API Gateway ─┬─► Lambda "alta"     (escribe) ─┬─► DynamoDB
                                                    └─► Lambda "consulta" (lee)     ─┘
Secretaría ──► Cognito (usuario + contraseña) ──► token JWT ──► API Gateway lo comprueba
CloudWatch (panel + una alarma por servicio) ──► SNS ──► correo de soporte
```

| Ruta | Quién | Servicio |
|---|---|---|
| `GET /ciclos` | Cualquiera | consulta |
| `POST /matriculas` | Cualquiera | alta |
| `GET /matriculas/{id}` | Cualquiera con su código | consulta |
| `GET /matriculas` | **Solo secretaría** (login con Cognito) | consulta |
| `PATCH /matriculas/{id}` | **Solo secretaría** (login con Cognito) | alta |

Todo es serverless: si nadie usa la app, no se paga. Se crea tres veces, una por entorno, con el mismo código.

## Qué hay en el repositorio

| Carpeta | Qué es |
|---|---|
| `bootstrap/` | Se aplica **una vez en cada cuenta** desde tu portátil: bucket del estado de Terraform y acceso de GitHub a AWS con OIDC (rol de plan y rol de apply). |
| `infra/` | La aplicación en Terraform. Un fichero por pieza: `storage.tf`, `lambda.tf`, `api.tf`, `cognito.tf`, `web.tf` (S3 + CloudFront) y `monitoring.tf`. |
| `infra/envs/` | `comun.tfvars` (lo que comparten los tres, como los ciclos) y una carpeta por entorno (`dev/`, `pre/`, `pro/`) con su `terraform.tfvars` y su `backend.hcl` (dónde se guarda su estado). |
| `app/lambda/` | Los dos microservicios en Python: `alta.py` y `consulta.py`. |
| `app/web/` | La web. El botón **Acceso secretaría** (o `?secretaria=1`) lleva al login y al listado con aceptar y rechazar. |
| `.github/workflows/deploy.yml` | El pipeline: plan en cada Pull Request; dev, pre y pro al hacer merge. |
| `Makefile` | Terraform en local: `make dev`, `make apply-pre`, `make output-pro`... (`make` a secas, para la ayuda). |
| `scripts/` | Terraform a mano (`entorno.sh`), bootstrap por cuenta, configuración de GitHub, prueba tras el despliegue, simulador de matrículas y borrado de matrículas. |
| `docs/guion.md` | El guion del taller, paso a paso. |

## Preparación (hazlo uno o dos días antes)

### 1. AWS

**Cada entorno vive en su propia cuenta de AWS**, como en una empresa: un error en dev no puede tocar pro.

| Entorno | Cuenta | Perfil de AWS CLI |
|---|---|---|
| dev | `jag-dev` | `jag-dev` |
| pre | `jag-pre` | `jag-pre` |
| pro | `jag-prod` | `jag-prod` |

1. Usa tus **cuentas personales** de AWS, nunca las de la empresa.
2. Crea una **alerta de presupuesto** (por ejemplo, 5 $) en Billing → Budgets.
3. Inicia sesión en la AWS CLI: `aws sso login --sso-session jag`.

El `Makefile` y los scripts (`entorno.sh`, `bootstrap.sh`, `reset-matriculas.sh`) eligen el perfil según el entorno e **ignoran el `AWS_PROFILE` que tengas exportado**. Además, Terraform comprueba la cuenta (`allowed_account_ids`): si las credenciales son de otra cuenta, se para antes de tocar nada.

### 2. Bootstrap (una vez en cada cuenta)

```bash
./scripts/bootstrap.sh dev
./scripts/bootstrap.sh pre
./scripts/bootstrap.sh pro
```

En cada cuenta crea:
- El bucket del estado de Terraform (`matriculas-tfstate-<cuenta>`).
- La conexión OIDC con GitHub.
- Dos roles para GitHub Actions:
  - **`github-matriculas-plan`**: solo lectura. Lo usan los planes, también los de las Pull Requests.
  - **`github-matriculas-apply`**: despliega. **AWS solo deja usarlo desde el environment de GitHub de su entorno.** El de pro, solo desde el job que alguien ha aprobado.

El estado del bootstrap es local, un workspace por cuenta (`bootstrap/terraform.tfstate.d/<entorno>/`).

### 3. GitHub

1. Crea la organización **`taller-salesianos-cloud`** en <https://github.com/account/organizations/new> (plan Free). Es lo único que se hace a mano.
2. Ejecuta, con todo commiteado en `main`:
   ```bash
   ALERT_EMAIL=tu@correo ./scripts/github-setup.sh
   ```
   El script:
   - Crea el repositorio **público** en la organización y sube `main`. Las aprobaciones de entorno son gratis en repositorios públicos.
   - Crea los secrets `AWS_ACCOUNT_DEV`, `AWS_ACCOUNT_PRE` y `AWS_ACCOUNT_PRO` (la cuenta de cada entorno, sacada de tus perfiles: no está en el repo y GitHub la oculta en los logs) y las variables `AWS_REGION` y `ALERT_EMAIL`.
   - Crea los entornos `dev`, `pre` y `pro`, que solo se despliegan desde `main`. **`pro` pide aprobación obligatoria** (por defecto la tuya; para otra persona: `APROBADOR=usuario`).
   - Protege `main`: solo se cambia con Pull Request y con los planes de los tres entornos en verde.

### El pipeline

| Cuándo | Qué hace |
|---|---|
| Pull Request a `main` | `plan` de dev, pre y pro. No cambia nada. El plan sale en el resumen de cada job. |
| Merge a `main` | Despliega **solo dev** (plan → apply → prueba). |
| Merge con `[deploy pre]` en el título de la PR | dev → pre. Si dev falla, pre no se toca. |
| Merge con `[deploy pro]` en el título de la PR | dev → pre → pro. **Pro espera aprobación** antes del apply. |
| A mano: Actions → **deploy** → Run workflow | Un solo entorno, elegido en el desplegable. Pro, con aprobación. |
| A mano: Actions → **destroy** → Run workflow | Borra un entorno. Hay que escribir su nombre para confirmar; pro, además, con aprobación. |

El destroy es solo manual a propósito: un `[destroy]` colado en un mensaje de commit borraría un entorno entero con sus datos. Un deploy se puede repetir; un destroy no se deshace.

Ficheros: `.github/workflows/deploy.yml` y `destroy.yml` deciden qué se hace y dónde; `terraform.yml` hace el plan y el apply (o destroy) de un entorno.

### 4. Correos de alarma

1. El correo **no se guarda en Git** (el repositorio es público): va en GitHub como **secret** `ALERT_EMAIL` (el pipeline lo usa y GitHub lo oculta en los logs públicos) y como **variable** `ALERT_EMAIL` (los secrets no se pueden leer desde fuera). El `Makefile` y `entorno.sh` leen la variable, así que local y pipeline usan siempre el mismo correo. Si a mano no lo pones (`TF_VAR_alert_email`), un `apply` en local **borra la suscripción**.
2. Tras el primer despliegue, AWS manda un correo de confirmación por entorno: **hay que pulsar el enlace**, si no, no llegan las alarmas.

### 5. Terraform en local (mismo estado que el pipeline)

Cada cuenta tiene su bucket de estado y el entorno va en su prefijo. El pipeline y tu portátil usan **exactamente el mismo estado**:

```
jag-dev  → s3://matriculas-tfstate-<cuenta dev>/dev/matriculas/terraform.tfstate
jag-pre  → s3://matriculas-tfstate-<cuenta pre>/pre/matriculas/terraform.tfstate
jag-prod → s3://matriculas-tfstate-<cuenta pro>/pro/matriculas/terraform.tfstate
```

Para trabajar a mano, con los comandos de Terraform de siempre:

```bash
aws sso login --sso-session jag          # una vez al día
source scripts/entorno.sh pre            # elige perfil, cuenta y hace el init de pre
terraform plan  -var-file=envs/comun.tfvars -var-file=envs/pre/terraform.tfvars
terraform apply -var-file=envs/comun.tfvars -var-file=envs/pre/terraform.tfvars
terraform output
```

Para cambiar de entorno: `source scripts/entorno.sh dev` (o `pro`).

Protecciones:
- **Perfil**: se usa el del entorno aunque tengas otro `AWS_PROFILE` exportado.
- **Cuenta**: si las credenciales son de otra cuenta, Terraform se para (`allowed_account_ids`).
- **Entorno**: si has hecho el init de pre y usas el tfvars de dev, Terraform se para con "Invalid value for variable". Sin esto, intentaría convertir pre en dev.
- **Bloqueo**: si el pipeline está aplicando a la vez, Terraform espera o falla por el bloqueo del estado (`use_lockfile`). Nunca escriben los dos a la vez.

**Con el Makefile**, más cómodo, desde la raíz del repo:

| Comando | Qué hace |
|---|---|
| `make login` | `aws sso login` (una vez al día) |
| `make dev` / `make pre` / `make pro` | Plan del entorno |
| `make apply-dev` | Apply (en pro hay que añadir `CONFIRMAR=pro`) |
| `make output-dev` | Salidas: `web_url`, `secretaria_url`... |
| `make prueba-dev` | La misma prueba que hace el pipeline tras desplegar |
| `make clave-dev` | Contraseña del usuario `secretaria` |
| `make destroy-dev CONFIRMAR=dev` | Borra el entorno |

Cada entorno tiene su propia carpeta de Terraform (`infra/.terraform-<entorno>`), así que `make dev` y luego `make pre` no necesitan `init -reconfigure` y no pueden mezclar estados.

> En una empresa, en local solo tendrías permisos de lectura en pro: los cambios en pro van **siempre** por el pipeline con aprobación. Aquí tu usuario es administrador de las tres cuentas, así que `entorno.sh pro` te lo recuerda.

### 6. Primer despliegue con el pipeline

1. Mergea una Pull Request con `[deploy pro]` en el título (o lanza **deploy** a mano entorno por entorno). En pro, aprueba el despliegue.
2. En el log de cada job tienes las salidas: `web_url`, `secretaria_url`, `api_url`, `dashboard_url` y `usuarios_secretaria`.
   - Los usuarios de secretaría (`secretaria` y `direccion`, en `envs/comun.tfvars`) los crea Terraform en Cognito. Su contraseña la genera Terraform y está cifrada en SSM, nunca en Git. Para verla:
     `aws ssm get-parameter --with-decryption --name /matriculas-pro/secretaria/secretaria --query Parameter.Value --output text`
3. Pide y acepta una matrícula y **ensaya el incidente entero** (`docs/guion.md`).
4. Graba un vídeo del ensayo como plan B.
5. Deja los datos limpios: `./scripts/reset-matriculas.sh pro`.

## Después de la charla: borrar todo

Desde tu portátil, para cada entorno:

```bash
make destroy-pro CONFIRMAR=pro
make destroy-pre CONFIRMAR=pre
make destroy-dev CONFIRMAR=dev
```
 Al final, vacía el bucket del estado de cada cuenta y destruye el bootstrap: `cd bootstrap && terraform workspace select <entorno>` y `terraform destroy -var=entorno=<entorno> -var=aws_account_id=<cuenta>` con el perfil de esa cuenta.

## Notas

- **Región:** `eu-west-1` (Irlanda), que está activa en todas las cuentas. `eu-south-2` (España) habría que activarla antes en la cuenta. Para cambiarla: `envs/*/terraform.tfvars`, `envs/*/backend.hcl`, el bootstrap y la variable `AWS_REGION` de GitHub.
- **Web con HTTPS:** CloudFront delante de un bucket S3 privado (OAC). La API va por el mismo dominio (`/api/*`), así que no hace falta CORS. La URL directa de API Gateway sigue existiendo: los datos los protege el token de Cognito y el límite de peticiones. Para cerrarla del todo haría falta un dominio propio. Crear o borrar la distribución tarda unos minutos por entorno: no lo hagas en directo.
- **Permisos del pipeline:** el rol de GitHub solo puede tocar los servicios de la aplicación y los roles `matriculas-*`. En una empresa se afinaría todavía más.
