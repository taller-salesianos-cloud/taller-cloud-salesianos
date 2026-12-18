# Guion del taller (30 minutos)

**El encargo:** el centro quiere sacar las matrículas del papel y de la cola de secretaría. Montamos una aplicación en AWS con **dos microservicios**: **alta** (pedir matrícula y que secretaría la acepte o rechace) y **consulta** (ver el estado: pendiente, aceptada o rechazada). Cualquiera puede pedir matrícula y consultar **la suya** con su código; **el listado de todos y aceptar/rechazar es solo para secretaría**, protegido con **login en Amazon Cognito**: API Gateway solo deja pasar peticiones con un token válido.

Juan hace de **Cloud & DevOps**. Si está Raúl, hace de **soporte**; si no, Juan hace los dos papeles. La infraestructura de los tres entornos ya está creada desde antes: en directo solo se despliegan cambios.

## Antes de empezar (en la mesa)

- Pestañas abiertas:
  - Repositorio en GitHub (pestaña **Actions**).
  - Web de pro (`web_url`) y la vista de secretaría (`secretaria_url`).
  - Panel de CloudWatch de dev y de pro.
- La contraseña del usuario `secretaria` de pro, copiada para pegarla en el login:
  `aws ssm get-parameter --with-decryption --name /matriculas-pro/secretaria/secretaria --query Parameter.Value --output text`
- Datos limpios: `./scripts/reset-matriculas.sh pro` y `./scripts/reset-matriculas.sh dev`.
- Unas matrículas de ejemplo en pro: `./scripts/simular-matriculas.sh <api_url_de_pro> 8`.
- El móvil con sonido, para que se oiga el correo de la alarma.
- El vídeo de plan B abierto en otra pestaña.

## 1. La app funcionando (4 min)

1. En la web de pro, pide una matrícula en directo (un nombre de alguien de clase). Sale **pendiente** y te da un **código**.
2. Pulsa **"Ver todas las matrículas"** desde la vista de alumno: **Acceso denegado (401)**.
   > "Cualquiera puede pedir matrícula y ver la suya. Pero los nombres de todos los alumnos son datos personales: eso solo secretaría."
3. Pulsa **Acceso secretaría**. Primero una contraseña inventada: Cognito dice "Usuario o contraseña incorrectos". Luego la buena: aparece el listado.
   > "Cognito nos da un token firmado que caduca en una hora. API Gateway comprueba la firma en cada petición: la web no decide nada, decide AWS."
4. Acepta la matrícula. En la web del alumno pasa a **aceptada**.
5. Enseña el panel de pro (peticiones por microservicio, sin errores) y, si quieres, el user pool `matriculas-pro-secretaria` en la consola de Cognito: ahí están los usuarios de secretaría.

> "Esto es producción: lo que usa el centro. Ahora vamos a cambiar algo sin romperlo."

## 2. Pedimos un cambio (5 min) · TALLER-9

1. Nueva rama: `git switch -c feat/TALLER-9-nuevo-ciclo`.
2. En `infra/envs/comun.tfvars`, añade un ciclo a la lista (por ejemplo `"Ciberseguridad"`).
3. `git commit` y `git push`, y abre la Pull Request con el título **`TALLER-9: nuevo ciclo [deploy pro]`**.
   > "La etiqueta `[deploy pro]` le dice al pipeline hasta dónde llegar. Sin ella, el merge solo despliega dev."
4. En **Actions** se ejecuta el **plan** de los tres entornos: "Terraform nos dice exactamente qué va a cambiar: solo la configuración de las dos Lambdas".

### Opcional: probarlo antes en local (2 min)

Antes de la Pull Request, enseña que se puede probar desde el portátil contra el mismo estado que usa el pipeline:

```bash
source scripts/entorno.sh dev
terraform plan -var-file=envs/comun.tfvars -var-file=envs/dev/terraform.tfvars
```

> "El mismo plan que va a salir en la Pull Request, pero en 20 segundos y sin hacer commit."

Si quieres, enseña también la protección: `terraform plan -var-file=envs/comun.tfvars -var-file=envs/pre/terraform.tfvars` estando en dev falla con "Invalid value for variable".
> "Si me equivoco de entorno, Terraform se para antes de tocar nada."

## 3. Merge: dev y pre, solos (5 min)

1. Haz el merge de la Pull Request.
2. El pipeline despliega en **dev**, prueba los dos microservicios y pasa a **pre**.
3. Abre la web de dev: el desplegable ya tiene el ciclo nuevo, con la etiqueta DEV.

> "Nadie ha entrado en AWS. Todo lo ha hecho el pipeline a partir de lo que hay en Git."

## 4. Aprobación y pro (3 min)

1. El job **pro** se queda esperando: "Waiting for review".
2. Se aprueba desde GitHub (Review deployments → Approve). Lo hace Raúl, o Juan si está solo.
3. En la web de pro ya se puede pedir matrícula en el ciclo nuevo.

## 5. El incidente (8 min) · TALLER-10

1. Nueva rama: `git switch -c fix/TALLER-10-permisos-alta`.
2. En `infra/lambda.tf`, en el servicio `alta`, quita `"dynamodb:PutItem",`.
   > "Estamos limpiando permisos que parecen de sobra. Seguridad nos lo pide."
3. Pull Request: el plan sale limpio. "El plan dice qué cambia, no si la app va a funcionar."
4. Merge (la Pull Request también lleva `[deploy pro]` en el título). El pipeline aplica en **dev**: la prueba de **consulta pasa**, la de **alta falla**. El job se pone en rojo y **pre y pro ni se tocan**.
5. Abre la web de dev: el indicador de **consulta en verde** y el de **alta en rojo**. Se pueden ver las matrículas, pero no crear nuevas.
   > "Por esto son microservicios: se ha roto uno y el otro sigue dando servicio."
6. En 1 o 2 minutos **salta la alarma** `matriculas-dev-alta-errores` y llega el correo.
7. **Soporte** (Raúl o Juan):
   - Panel de dev: errores solo en "alta".
   - CloudWatch Logs, grupo `/aws/lambda/matriculas-dev-alta`: `AccessDeniedException ... dynamodb:PutItem`.
   - "Falta el permiso de crear filas en la tabla. Se lo paso a ingeniería."
8. **Ingeniería**: `git revert` del commit, Pull Request y merge. El pipeline vuelve a pasar por dev, pre y pro, y la alarma vuelve a OK.

> "Por esto existen dev y pre, y por esto existe soporte. Producción ni se ha enterado."

Si quieres provocar más errores mientras la alarma tarda: `./scripts/simular-matriculas.sh <api_url_de_dev> 10`.

## 6. Post-mortem (3 min)

Qué pasó, cómo se detectó, cuánto duró, qué impacto tuvo (ninguno en pro) y qué mejoramos (por ejemplo: revisar permisos con una prueba automática antes del merge).

## Bonus: el cuello de botella (si sobra tiempo)

1. Antes de la charla, despliega pro con `api_rate_limit = 2` y `api_burst_limit = 5` en `infra/envs/pro/terraform.tfvars`.
2. Lanza `./scripts/simular-matriculas.sh <api_url_de_pro> 40` desde dos terminales a la vez.
3. Salen respuestas 429: la API frena el exceso antes de llegar a las Lambdas.
4. En el panel se ve la línea "Rechazadas 4xx (límite)" y salta la alarma de límite.

> "El primer día de matrícula todos entran a la vez. Mejor frenar unas peticiones que caerse entera."

Después, vuelve a dejar los valores por defecto (50 y 100).

## Plan B

Si falla la WiFi o GitHub: pon el vídeo grabado del ensayo y cuéntalo encima.
