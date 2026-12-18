# Taller Cloud · Salesianos Pizarrales

Matrícula online para el centro, desplegada en AWS **como en una empresa de verdad**. Dos microservicios independientes: **alta** (pedir matrícula; secretaría acepta o rechaza) y **consulta** (ver el estado). Si uno falla, el otro sigue funcionando.

- Toda la infraestructura escrita en **Terraform**. Nada se toca a mano.
- Tres entornos: **dev → pre → pro**.
- Despliegue con **GitHub Actions** y **aprobación obligatoria antes de pro**.
- **Monitorización**: panel de CloudWatch y alarma por correo si algo falla.

## Arquitectura

```
                                  ┌─► Lambda "alta"     (escribe) ─┐
Navegador ──► S3 (web) ──► API Gateway                                ├─► DynamoDB
                             │    └─► Lambda "consulta" (lee)     ─┘
                             └─ rutas de secretaría ─► Lambda "autorizador" ─► clave en SSM
CloudWatch (panel + una alarma por servicio) ──► SNS ──► correo de soporte
```

| Ruta | Quién | Servicio |
|---|---|---|
| `GET /ciclos` | Cualquiera | consulta |
| `POST /matriculas` | Cualquiera | alta |
| `GET /matriculas/{id}` | Cualquiera con su código | consulta |
| `GET /matriculas` | **Solo secretaría** (authorizer) | consulta |
| `PATCH /matriculas/{id}` | **Solo secretaría** (authorizer) | alta |

Todo es serverless: si nadie usa la app, no se paga. Se crea tres veces, una por entorno, con el mismo código.

## Qué hay en el repositorio

| Carpeta | Qué es |
|---|---|
| `bootstrap/` | Se aplica **una vez** desde tu portátil: bucket del estado de Terraform y acceso de GitHub a AWS con OIDC. |
| `infra/` | La aplicación en Terraform. Un fichero por pieza: `storage.tf`, `lambda.tf`, `api.tf`, `web.tf` y `monitoring.tf`. |
| `infra/envs/` | Lo que cambia entre entornos: `comun.tfvars` (ciclos ofertados), `dev`/`pre`/`pro.tfvars` y dónde se guarda el estado de cada uno. |
| `app/lambda/` | Los dos microservicios en Python (`alta.py` y `consulta.py`) y el authorizer de secretaría (`autorizador.py`). |
| `app/web/` | La web. Con `?secretaria=1` pide la clave de secretaría y muestra el listado con aceptar y rechazar. |
| `.github/workflows/deploy.yml` | El pipeline: plan en cada Pull Request; dev, pre y pro al hacer merge. |
| `scripts/` | Prueba tras el despliegue, simulador de matrículas y borrado de matrículas. |
| `docs/guion.md` | El guion del taller, paso a paso. |

## Preparación (hazlo uno o dos días antes)

### 1. AWS

1. Usa tu **cuenta personal** de AWS, nunca una de la empresa.
2. Crea una **alerta de presupuesto** (por ejemplo, 5 $) en Billing → Budgets.
3. Ten configurada la AWS CLI en tu portátil (`aws sts get-caller-identity` tiene que responder).

### 2. Bootstrap (una sola vez)

```bash
cd bootstrap
terraform init
terraform apply -var="github_repo=juan-cloudops/taller-cloud-salesianos"
```

Apunta las tres salidas: `aws_role_arn`, `tf_state_bucket` y `aws_region`.

### 3. GitHub

1. Crea el repositorio `taller-cloud-salesianos` como **público** y sube este código.
   - Las aprobaciones de entorno son gratis en repositorios públicos; en los privados hacen falta planes de pago de GitHub.
2. **Settings → Secrets and variables → Actions → Variables**: crea `AWS_ROLE_ARN`, `TF_STATE_BUCKET` y `AWS_REGION` con las salidas del bootstrap.
3. **Settings → Environments**: crea `dev`, `pre` y `pro`.
   - En `pro`, activa **Required reviewers** y añade a quien aprueba (Raúl y/o tú).
   - Si vas a aprobar tú mismo tus despliegues, deja **desactivado** "Prevent self-review".
4. **Settings → Branches**: protege `main` para que solo se cambie con Pull Request (opcional, pero muy de empresa).

### 4. Correos de alarma

1. Pon un correo en `alert_email` de `infra/envs/dev.tfvars`, `pre.tfvars` y `pro.tfvars`.
2. Tras el primer despliegue, AWS manda un correo de confirmación por entorno: **hay que pulsar el enlace**, si no, no llegan las alarmas.

### 5. Primer despliegue

0. Antes del primer push, ejecuta `terraform fmt -recursive` en `infra/` y `bootstrap/` para dejar el formato como lo espera Terraform.
1. Haz push a `main`. El pipeline crea dev y pre; en pro, aprueba el despliegue.
2. En el log de cada job tienes las salidas: `web_url`, `secretaria_url`, `api_url`, `dashboard_url` y `clave_secretaria_ssm`.
   - La clave de secretaría la genera Terraform y está cifrada en SSM, nunca en Git. Para verla:
     `aws ssm get-parameter --with-decryption --name /matriculas-pro/clave-secretaria --query Parameter.Value --output text`
3. Pide y acepta una matrícula y **ensaya el incidente entero** (`docs/guion.md`).
4. Graba un vídeo del ensayo como plan B.
5. Deja los datos limpios: `./scripts/reset-matriculas.sh pro`.

## Después de la charla: borrar todo

Desde tu portátil, para cada entorno:

```bash
cd infra
terraform init -reconfigure -backend-config=envs/pro.backend.hcl \
  -backend-config="bucket=<tf_state_bucket>" -backend-config="region=eu-south-2"
terraform destroy -var-file=envs/comun.tfvars -var-file=envs/pro.tfvars
```

Repite con `pre` y `dev`. Al final, vacía el bucket del estado y destruye `bootstrap/`.

## Notas

- **Región:** por defecto `eu-south-2` (España). Si algún servicio diera problemas allí, cambia a `eu-west-1` (Irlanda) en los `.tfvars`, en el bootstrap y en la variable `AWS_REGION`.
- **Web por HTTP:** S3 publica la web sin HTTPS. Para el taller sobra; en un proyecto real se pondría CloudFront delante.
- **Permisos del pipeline:** el rol de GitHub solo puede tocar los servicios de la aplicación y los roles `matriculas-*`. En una empresa se afinaría todavía más.
