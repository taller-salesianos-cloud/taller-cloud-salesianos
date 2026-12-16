# Guion del taller (30 minutos)

Juan hace de **Cloud & DevOps** y Raúl de **soporte**. La infraestructura de los tres entornos ya está creada desde el día anterior: en directo solo se despliegan cambios.

## Antes de empezar (en la mesa)

- Pestañas abiertas:
  - Repositorio en GitHub (pestaña **Actions**).
  - Vista para proyectar de pro: `projector_url`.
  - Panel de CloudWatch de dev y de pro (Raúl).
- Votos a cero: `./scripts/reset-votos.sh pro` y `./scripts/reset-votos.sh dev`.
- El móvil de Raúl con sonido, para que se oiga el correo de la alarma.
- El vídeo de plan B abierto en otra pestaña.

## 1. Votáis (3 min)

1. Proyecta la vista con el QR (`?proyector=1`).
2. Los alumnos votan y se ven las barras moverse.
3. **Raúl** enseña el panel de pro: suben las peticiones y no hay errores.

> "Esto es producción: lo que ve el cliente. Ahora vamos a cambiar algo sin romperlo."

## 2. Pedimos un cambio (5 min)

1. Nueva rama: `git switch -c cambio/nueva-pregunta`.
2. En `infra/envs/comun.tfvars`, cambia la pregunta (por ejemplo: "¿Qué nube vais a aprender primero?") y las opciones (`AWS`, `Azure`, `Google Cloud`, `Todavía no lo sé`).
3. `git commit` y `git push`, y abre la Pull Request.
4. En **Actions** se ejecuta el **plan** de los tres entornos. Enséñalo: "Terraform nos dice exactamente qué va a cambiar, y es solo la configuración de la Lambda".

## 3. Merge: dev y pre, solos (5 min)

1. Haz el merge de la Pull Request.
2. El pipeline despliega en **dev**, prueba que se puede votar y pasa a **pre**.
3. Abre la web de dev: ya sale la pregunta nueva, con la etiqueta DEV.

> "Nadie ha entrado en AWS. Todo lo ha hecho el pipeline a partir de lo que hay en Git."

## 4. Aprobación y pro (3 min)

1. El job **pro** se queda esperando: "Waiting for review".
2. **Raúl** lo aprueba desde su cuenta de GitHub (Review deployments → Approve).
3. La pregunta cambia en la pantalla del proyector y los alumnos vuelven a votar.

## 5. El incidente (8 min)

1. Nueva rama: `git switch -c limpieza/permisos-lambda`.
2. En `infra/lambda.tf` quita `"dynamodb:UpdateItem",` de `dynamodb_actions`.
   > "Estamos limpiando permisos que parecen de sobra. Seguridad nos lo pide."
3. Pull Request: el plan sale limpio, sin errores. "El plan solo dice qué cambia, no si la app va a funcionar."
4. Merge. El pipeline aplica en **dev** y la **prueba tras el despliegue falla**: el job se pone en rojo y **pre y pro ni se tocan**.
5. La prueba ha generado errores en la Lambda: en 1 o 2 minutos **salta la alarma** y a Raúl le llega el correo.
6. **Raúl**:
   - Panel de dev: aparecen errores.
   - CloudWatch Logs del grupo `/aws/lambda/encuesta-dev`: `AccessDeniedException ... dynamodb:UpdateItem`.
   - "Falta el permiso de escribir en la tabla. Se lo paso a ingeniería."
7. **Juan**: `git revert` del commit, Pull Request y merge. El pipeline vuelve a pasar por dev, pre y pro, y la alarma vuelve a OK.

> "Por esto existen dev y pre, y por esto existe soporte. Producción ni se ha enterado."

Si queréis provocar más errores mientras la alarma tarda: `./scripts/simular-votos.sh <api_url_de_dev> 20`.

## 6. Bonus: tumbad la app (si sobra tiempo)

1. Antes de la charla, despliega pro con `lambda_reserved_concurrency = 1` en `infra/envs/pro.tfvars`.
2. Pide a todos que voten a la vez, muchas veces.
3. Raúl enseña la gráfica de "Rechazadas por saturación" y la alarma de saturación.

Ojo: las cuentas nuevas de AWS a veces tienen un límite total de 10 ejecuciones a la vez y AWS no deja reservar concurrencia. Si `terraform apply` da error con este valor, déjalo en `-1` y sáltate el bonus.

## Plan B

Si falla la WiFi o GitHub: pon el vídeo grabado del ensayo y cuéntalo encima.
