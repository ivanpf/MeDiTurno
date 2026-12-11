-- MeDiTurno: usuarios de prueba para los dos profesores que revisan la aplicación (un funcionario, un médico y un paciente cada uno),
-- con datos alrededor de HOY (en Montevideo): historia de las últimas 3 semanas y turnos y reservas de las próximas 2 semanas
-- (de sobra para revisar de hoy al 18 de diciembre de 2026). Las cuentas están creadas en Firebase (proyecto mediturno-auth-db915):
-- el correo y la contraseña de cada una están en secrets/credenciales-profesores.txt (carpeta ignorada por Git).
--
-- Solo se ejecuta con el perfil `dev` (igual que R__zz_datos_de_prueba.sql, que corre antes: Flyway ordena las repetibles por nombre).
-- Es un script aparte porque el principal no hace nada cuando la base ya tiene datos (como la de la nube): este solo mira si
-- ya están los usuarios de los profesores, así que se aplica una vez sobre cualquier base que tenga el seed principal.
-- Si falta el seed principal (no hay especialidades o pacientes del padrón de prueba) no hace nada.
--
-- Qué crea:
--   * Consultorios C06 (Médico 1) y C07 (Médico 2).
--   * Médico 1 (Clínica Médica y Cardiología): Clínica Médica todos los días de 8 a 13, Cardiología hoy de 18 a 21 y dentro de 3 días
--     de 14 a 17.
--   * Médico 2 (Clínica Médica y Dermatología): Clínica Médica todos los días de 13 a 18 y Dermatología dentro de 2 días de 8 a 11
--     (requiere pase: el paciente 2 tiene uno vigente).
--   * Cada paciente: historia clínica con tres atenciones de su médico, una reserva vencida, una cancelada, una con la orden emitida
--     hoy (el médico la ve en «Mis pacientes»), dos próximas (una a menos de 48 horas y otra que se puede cancelar), un pase vigente y avisos.
--   * Reservas de otros pacientes del padrón de prueba en todos los turnos, para que los funcionarios emitan órdenes hoy (CU-15, CU-16),
--     y atenciones pasadas para el historial de cada médico (CU-26).

CREATE OR REPLACE FUNCTION pg_temp.historia_de(p_paciente bigint, p_ahora timestamp) RETURNS bigint AS $f$
DECLARE
    v_historia bigint;
BEGIN
    SELECT id_historia_clinica INTO v_historia FROM historia_clinica WHERE id_paciente = p_paciente ORDER BY id_historia_clinica LIMIT 1;
    IF v_historia IS NULL THEN
        INSERT INTO historia_clinica (id_paciente, antecedentes, fecha_apertura, fecha_actualizacion)
        VALUES (p_paciente, NULL, p_ahora - INTERVAL '90 days', p_ahora)
        RETURNING id_historia_clinica INTO v_historia;
    END IF;
    RETURN v_historia;
END;
$f$ LANGUAGE plpgsql;

DO $$
DECLARE
    v_dias CONSTANT text[] := ARRAY['LUNES', 'MARTES', 'MIERCOLES', 'JUEVES', 'VIERNES', 'SABADO', 'DOMINGO'];
    v_ahora CONSTANT timestamp := date_trunc('second', now() AT TIME ZONE 'America/Montevideo');
    v_hoy CONSTANT date := (now() AT TIME ZONE 'America/Montevideo')::date;

    v_f1 bigint; v_f2 bigint;
    v_m1 bigint; v_m2 bigint;
    v_p1 bigint; v_p2 bigint;
    v_pool bigint[];
    v_n int;

    v_i int;
    v_med bigint;
    v_func bigint;
    v_pac bigint;
    v_pase bigint;
    v_pase2 bigint;
    c record;
    r record;
    o record;
    k int;
    k_desde int;
    k_hasta int;
    v_paciente bigint;
    v_hist bigint;
    v_reserva bigint;
    v_orden bigint;
    v_consulta bigint;
    v_hora timestamp;
    v_idx int;
    v_motivo text;
    v_obs text;
    v_ind text;
    v_materia text;

    v_clin CONSTANT text[] := ARRAY[
        ARRAY['Control general anual.', 'Buen estado general. Peso estable. Presión arterial 120/80.',
              'Análisis de sangre de rutina. Control en un año.'],
        ARRAY['Fiebre y tos de tres días.', 'Cuadro respiratorio alto de origen viral. Pulmones sin ruidos agregados.',
              'Paracetamol si hay fiebre. Abundante líquido. Consultar si no mejora en cinco días.'],
        ARRAY['Dolor lumbar.', 'Contractura muscular paravertebral. Sin signos neurológicos.',
              'Calor local y antiinflamatorio por cinco días. Evitar levantar peso.'],
        ARRAY['Renovación de medicación crónica.', 'Paciente estable con el tratamiento actual.', 'Se renueva la receta por tres meses.'],
        ARRAY['Dolor de cabeza frecuente.', 'Examen neurológico normal. Cefalea tensional.',
              'Registrar los episodios. Analgésico común si hace falta. Control en un mes.']];
    v_card CONSTANT text[] := ARRAY[
        ARRAY['Control de presión arterial.', 'Presión arterial 135/85. Ritmo regular, sin soplos.',
              'Continuar con la medicación habitual. Dieta baja en sal. Control en tres meses.'],
        ARRAY['Palpitaciones ocasionales.', 'Electrocardiograma normal. Sin signos de arritmia durante la consulta.',
              'Holter de 24 horas. Reducir el consumo de café.'],
        ARRAY['Dolor en el pecho al hacer esfuerzos.', 'Examen físico sin alteraciones. Electrocardiograma en reposo normal.',
              'Ergometría. Consultar en emergencia si el dolor aparece en reposo.']];
BEGIN
    IF EXISTS (SELECT 1 FROM usuario WHERE correo = 'cf.medico@mediturno.com') THEN
        RAISE NOTICE 'Los usuarios de los profesores ya existen: no se cargan.';
        RETURN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM especialidad WHERE codigo = 'CLIN') OR NOT EXISTS (SELECT 1 FROM especialidad WHERE codigo = 'CARD')
       OR NOT EXISTS (SELECT 1 FROM especialidad WHERE codigo = 'DERM') THEN
        RAISE NOTICE 'Falta el seed principal (especialidades CLIN, CARD y DERM): no se cargan los usuarios de los profesores.';
        RETURN;
    END IF;

    -- ------------------------------------------------------------------ usuarios (con su cuenta de Firebase)
    INSERT INTO usuario (correo, estado, proveedor_acceso, fecha_creacion, cedula, nombre, apellido, fecha_nacimiento, telefono, firebase_uid) VALUES
        ('cf.funcionario@mediturno.com', 'ACTIVO', 'PASSWORD', v_ahora - INTERVAL '60 days', '9.100.001-1', 'Funcionario', 'CF', '1984-03-14', '099 100 001', 'XZuenHyNiPV9tJu05Dic7W3yhqc2'),
        ('cf.medico@mediturno.com',      'ACTIVO', 'PASSWORD', v_ahora - INTERVAL '60 days', '9.100.002-2', 'Médico',      'CF', '1978-06-21', '099 100 002', 'NVpHxPbF3ZQBMxHhV3S6t6Cu7kH3'),
        ('cf.paciente@mediturno.com',    'ACTIVO', 'PASSWORD', v_ahora - INTERVAL '60 days', '9.100.003-3', 'Paciente',    'CF', '1985-09-02', '099 100 003', 'uzXNrVWjMAPHZ6m2bWKy9ma7HbR2'),
        ('fa.funcionario@mediturno.com', 'ACTIVO', 'PASSWORD', v_ahora - INTERVAL '60 days', '9.100.004-4', 'Funcionario', 'FA', '1987-01-30', '099 100 004', 'irIjmA43jdhAUqVoDmLc6BKxjcm2'),
        ('fa.medico@mediturno.com',      'ACTIVO', 'PASSWORD', v_ahora - INTERVAL '60 days', '9.100.005-5', 'Médico',      'FA', '1976-11-08', '099 100 005', 'KofngCw249Nb1xSEGabno4gYrSJ2'),
        ('fa.paciente@mediturno.com',    'ACTIVO', 'PASSWORD', v_ahora - INTERVAL '60 days', '9.100.006-6', 'Paciente',    'FA', '1990-05-17', '099 100 006', 'sXe0DiHxENRakTb8cv0Eg3b0WKo1');

    SELECT id_usuario INTO v_f1 FROM usuario WHERE correo = 'cf.funcionario@mediturno.com';
    SELECT id_usuario INTO v_m1 FROM usuario WHERE correo = 'cf.medico@mediturno.com';
    SELECT id_usuario INTO v_p1 FROM usuario WHERE correo = 'cf.paciente@mediturno.com';
    SELECT id_usuario INTO v_f2 FROM usuario WHERE correo = 'fa.funcionario@mediturno.com';
    SELECT id_usuario INTO v_m2 FROM usuario WHERE correo = 'fa.medico@mediturno.com';
    SELECT id_usuario INTO v_p2 FROM usuario WHERE correo = 'fa.paciente@mediturno.com';

    INSERT INTO funcionario (id_usuario) VALUES (v_f1), (v_f2);
    INSERT INTO medico (id_usuario, matricula) VALUES (v_m1, 'MAT-2001'), (v_m2, 'MAT-2002');
    INSERT INTO medico_especialidad (id_medico, codigo_especialidad) VALUES (v_m1, 'CLIN'), (v_m1, 'CARD'), (v_m2, 'CLIN'), (v_m2, 'DERM');
    INSERT INTO paciente (id_usuario, domicilio, fecha_alta) VALUES
        (v_p1, 'Av. 18 de Julio 1000', v_ahora - INTERVAL '60 days'),
        (v_p2, 'Bulevar España 2000', v_ahora - INTERVAL '60 days');

    INSERT INTO consultorio (codigo, ubicacion, nombre, descripcion, estado) VALUES
        ('C06', 'Segundo piso', 'Consultorio 6', NULL, 'ACTIVO'),
        ('C07', 'Segundo piso', 'Consultorio 7', NULL, 'ACTIVO')
    ON CONFLICT (codigo) DO NOTHING;

    -- ------------------------------------------------------------------ turnos semanales
    -- Rigen desde hace 3 semanas (tienen historia). Un turno por cada día de la semana, para que cualquier día de la semana próxima
    -- haya atención. Ningún médico ni consultorio tiene dos turnos superpuestos.
    INSERT INTO turno_semanal (id_medico, codigo_especialidad, codigo_consultorio, dia, hora_inicio, hora_fin, cupo_maximo, vigente_desde, estado)
    SELECT v_m1, 'CLIN', 'C06', v_dias[EXTRACT(ISODOW FROM v_hoy + d)::int], '08:00', '13:00', 10, v_hoy - 21, 'ACTIVO'
    FROM generate_series(0, 6) AS d;
    INSERT INTO turno_semanal (id_medico, codigo_especialidad, codigo_consultorio, dia, hora_inicio, hora_fin, cupo_maximo, vigente_desde, estado) VALUES
        (v_m1, 'CARD', 'C06', v_dias[EXTRACT(ISODOW FROM v_hoy)::int],     '18:00', '21:00', 9, v_hoy - 21, 'ACTIVO'),
        (v_m1, 'CARD', 'C06', v_dias[EXTRACT(ISODOW FROM v_hoy + 3)::int], '14:00', '17:00', 9, v_hoy - 21, 'ACTIVO');
    INSERT INTO turno_semanal (id_medico, codigo_especialidad, codigo_consultorio, dia, hora_inicio, hora_fin, cupo_maximo, vigente_desde, estado)
    SELECT v_m2, 'CLIN', 'C07', v_dias[EXTRACT(ISODOW FROM v_hoy + d)::int], '13:00', '18:00', 10, v_hoy - 21, 'ACTIVO'
    FROM generate_series(0, 6) AS d;
    INSERT INTO turno_semanal (id_medico, codigo_especialidad, codigo_consultorio, dia, hora_inicio, hora_fin, cupo_maximo, vigente_desde, estado) VALUES
        (v_m2, 'DERM', 'C07', v_dias[EXTRACT(ISODOW FROM v_hoy + 2)::int], '08:00', '11:00', 8, v_hoy - 21, 'ACTIVO');

    -- Las fechas: desde que rige cada turno hasta las próximas 8 semanas (la ventana de reserva). Las pasadas, FINALIZADA.
    INSERT INTO ocurrencia_turno (id_turno_semanal, fecha, cupos, hora_inicio, hora_fin, ocurrencia_turno_estado)
    SELECT t.id_turno_semanal, d.fecha, t.cupo_maximo, t.hora_inicio, t.hora_fin,
           CASE WHEN d.fecha < v_hoy THEN 'FINALIZADA' ELSE 'HABILITADA' END
    FROM turno_semanal t
    CROSS JOIN LATERAL (SELECT g::date AS fecha FROM generate_series(t.vigente_desde, v_hoy + 56, INTERVAL '1 day') AS g) AS d
    WHERE t.id_medico IN (v_m1, v_m2) AND t.dia = v_dias[EXTRACT(ISODOW FROM d.fecha)::int];

    -- ------------------------------------------------------------------ pacientes del padrón de prueba (para llenar los turnos)
    SELECT array_agg(u.id_usuario ORDER BY u.cedula) INTO v_pool
    FROM usuario u JOIN paciente p ON p.id_usuario = u.id_usuario
    WHERE u.estado = 'ACTIVO' AND u.correo LIKE '%@mediturno.test' AND u.fecha_nacimiento < '2005-01-01'
      AND u.correo <> 'joaquin.viera@mediturno.test';
    v_n := COALESCE(array_length(v_pool, 1), 0);

    -- ------------------------------------------------------------------ historia clínica de los dos pacientes
    INSERT INTO historia_clinica (id_paciente, antecedentes, fecha_apertura, fecha_actualizacion) VALUES
        (v_p1, 'Sin alergias conocidas. Asma leve en la infancia.', v_ahora - INTERVAL '60 days', v_ahora),
        (v_p2, 'Alergia a la penicilina. Sin otros antecedentes de importancia.', v_ahora - INTERVAL '60 days', v_ahora);

    -- ------------------------------------------------------------------ casos propios de cada paciente
    FOR v_i IN 1..2 LOOP
        v_med := CASE v_i WHEN 1 THEN v_m1 ELSE v_m2 END;
        v_func := CASE v_i WHEN 1 THEN v_f1 ELSE v_f2 END;
        v_pac := CASE v_i WHEN 1 THEN v_p1 ELSE v_p2 END;
        v_hist := pg_temp.historia_de(v_pac, v_ahora);

        FOR c IN SELECT * FROM (VALUES
                    (-21, 'CLIN', 3, 'ATENDIDA'),
                    (-14, 'CLIN', 3, 'ATENDIDA'),
                    (-7,  'CLIN', 3, 'ATENDIDA'),
                    (-6,  'CLIN', 3, 'VENCIDA'),
                    (-5,  'CLIN', 3, 'CANCELADA'),
                    (0,   'CLIN', 1, 'ORDEN_EMITIDA'),
                    (1,   'CLIN', 3, 'VIGENTE'),
                    (3,   'CARD', 3, 'VIGENTE'),
                    (5,   'CLIN', 3, 'VIGENTE')) AS x(desplazamiento, esp, numero, estado)
                 ORDER BY x.desplazamiento LOOP
            SELECT oc.id_ocurrencia_turno, oc.fecha, oc.hora_inicio, oc.hora_fin, oc.cupos INTO o
            FROM ocurrencia_turno oc JOIN turno_semanal t ON t.id_turno_semanal = oc.id_turno_semanal
            WHERE t.id_medico = v_med AND t.codigo_especialidad = c.esp AND oc.fecha = v_hoy + c.desplazamiento
            ORDER BY oc.id_ocurrencia_turno LIMIT 1;
            IF NOT FOUND THEN
                CONTINUE;   -- el médico 2 no atiende Cardiología
            END IF;
            v_hora := o.fecha + o.hora_inicio + (c.numero - 1) * (o.hora_fin - o.hora_inicio) / o.cupos;

            IF c.estado = 'ATENDIDA' THEN
                INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva)
                VALUES (v_pac, o.id_ocurrencia_turno, c.numero, 'ATENDIDA', v_hora - INTERVAL '5 days') RETURNING id_reserva INTO v_reserva;
                INSERT INTO orden (id_paciente, id_funcionario, id_reserva, fecha_emision, orden_estado)
                VALUES (v_pac, v_func, v_reserva, v_hora - INTERVAL '20 minutes', 'UTILIZADA') RETURNING numero_orden INTO v_orden;
                v_idx := (abs(c.desplazamiento) / 7) % 5 + 1;
                INSERT INTO consulta (id_paciente, id_medico, id_historia_clinica, id_reserva, numero_orden, fecha, motivo, observaciones, indicaciones, fecha_registro)
                VALUES (v_pac, v_med, v_hist, v_reserva, v_orden, v_hora, v_clin[v_idx][1], v_clin[v_idx][2], v_clin[v_idx][3], v_hora + INTERVAL '15 minutes')
                RETURNING id_consulta INTO v_consulta;
                IF c.desplazamiento = -14 THEN
                    -- Pase vigente: Paciente CF a Traumatología (turno del Dr. Rossi, seed principal); Paciente FA a Dermatología (turno del Médico 2).
                    INSERT INTO pase (id_paciente, id_consulta, especialidad_origen, especialidad_destino, fecha_emision, pase_estado)
                    VALUES (v_pac, v_consulta, 'CLIN', CASE v_i WHEN 1 THEN 'TRAU' ELSE 'DERM' END, v_hora + INTERVAL '15 minutes', 'VIGENTE')
                    RETURNING id_pase INTO v_pase;
                    IF v_i = 2 THEN
                        v_pase2 := v_pase;
                    END IF;
                END IF;
                IF c.desplazamiento = -7 THEN
                    INSERT INTO notificacion (id_usuario, id_consulta, fecha, estado, tipo, mensaje, canal, fecha_envio)
                    SELECT v_pac, v_consulta, v_hora + INTERVAL '15 minutes', estado, 'CONSULTA_REGISTRADA',
                           'Se incorporó nueva información a su historia clínica a partir de su consulta del ' || to_char(v_hora, 'DD/MM/YYYY')
                           || '. Puede consultarla desde MeDiTurno.', canal, v_hora + INTERVAL '15 minutes'
                    FROM (VALUES ('ENVIADA', 'APLICACION'), ('ENVIADA', 'EMAIL')) AS n(estado, canal);
                END IF;
            ELSIF c.estado = 'VENCIDA' THEN
                INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva)
                VALUES (v_pac, o.id_ocurrencia_turno, c.numero, 'VENCIDA', v_hora - INTERVAL '6 days');
            ELSIF c.estado = 'CANCELADA' THEN
                INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva, fecha_cancelacion, motivo_cancelacion)
                VALUES (v_pac, o.id_ocurrencia_turno, c.numero, 'CANCELADA', v_hora - INTERVAL '9 days', v_hora - INTERVAL '4 days', 'Cancelada por el paciente');
            ELSIF c.estado = 'ORDEN_EMITIDA' THEN
                INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva)
                VALUES (v_pac, o.id_ocurrencia_turno, c.numero, 'ORDEN_EMITIDA', v_ahora - INTERVAL '5 days') RETURNING id_reserva INTO v_reserva;
                INSERT INTO orden (id_paciente, id_funcionario, id_reserva, fecha_emision, orden_estado)
                VALUES (v_pac, v_func, v_reserva, v_ahora, 'EMITIDA');
            ELSE
                INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva)
                VALUES (v_pac, o.id_ocurrencia_turno, c.numero, 'VIGENTE', v_ahora - INTERVAL '2 days') RETURNING id_reserva INTO v_reserva;
                v_materia := CASE c.esp WHEN 'CARD' THEN 'Cardiología' ELSE 'Clínica Médica' END;
                INSERT INTO notificacion (id_usuario, id_reserva, fecha, estado, tipo, mensaje, canal, fecha_envio)
                VALUES (v_pac, v_reserva, v_ahora - INTERVAL '2 days', 'ENVIADA', 'RESERVA_CONFIRMADA',
                        'Su reserva ' || v_reserva || ' quedó confirmada: ' || v_materia || ' el ' || to_char(v_hora, 'DD/MM/YYYY') || ', número '
                        || c.numero || ', hora estimada de atención ~' || to_char(v_hora, 'HH24:MI') || '.', 'APLICACION', v_ahora - INTERVAL '2 days');
            END IF;
        END LOOP;
    END LOOP;

    -- El paciente 2 reserva Dermatología (dentro de 2 días) con su pase vigente.
    SELECT oc.id_ocurrencia_turno, oc.fecha, oc.hora_inicio, oc.hora_fin, oc.cupos INTO o
    FROM ocurrencia_turno oc JOIN turno_semanal t ON t.id_turno_semanal = oc.id_turno_semanal
    WHERE t.id_medico = v_m2 AND t.codigo_especialidad = 'DERM' AND oc.fecha = v_hoy + 2;
    v_hora := o.fecha + o.hora_inicio + 2 * (o.hora_fin - o.hora_inicio) / o.cupos;
    INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva, id_pase)
    VALUES (v_p2, o.id_ocurrencia_turno, 3, 'VIGENTE', v_ahora - INTERVAL '1 day', v_pase2) RETURNING id_reserva INTO v_reserva;
    INSERT INTO notificacion (id_usuario, id_reserva, fecha, estado, tipo, mensaje, canal, fecha_envio)
    VALUES (v_p2, v_reserva, v_ahora - INTERVAL '1 day', 'LEIDA', 'RESERVA_CONFIRMADA',
            'Su reserva ' || v_reserva || ' quedó confirmada: Dermatología el ' || to_char(v_hora, 'DD/MM/YYYY') || ', número 3, hora estimada de atención ~'
            || to_char(v_hora, 'HH24:MI') || '.', 'APLICACION', v_ahora - INTERVAL '1 day');

    IF v_n < 7 THEN
        RAISE NOTICE 'No hay suficientes pacientes del padrón de prueba para llenar los turnos de los profesores.';
        RETURN;
    END IF;

    -- ------------------------------------------------------------------ atenciones pasadas de otros pacientes (historial de cada médico)
    FOR r IN SELECT oc.id_ocurrencia_turno, oc.fecha, oc.hora_inicio, oc.hora_fin, oc.cupos, t.id_medico, t.codigo_especialidad
             FROM ocurrencia_turno oc JOIN turno_semanal t ON t.id_turno_semanal = oc.id_turno_semanal
             WHERE t.id_medico IN (v_m1, v_m2) AND t.codigo_especialidad IN ('CLIN', 'CARD') AND oc.fecha BETWEEN v_hoy - 21 AND v_hoy - 1
             ORDER BY oc.fecha, oc.id_ocurrencia_turno LOOP
        v_func := CASE WHEN r.id_medico = v_m1 THEN v_f1 ELSE v_f2 END;
        FOR k IN 1..2 LOOP
            v_paciente := v_pool[((r.id_ocurrencia_turno + k * 3) % v_n)::int + 1];
            v_hora := r.fecha + r.hora_inicio + (k - 1) * (r.hora_fin - r.hora_inicio) / r.cupos;
            v_hist := pg_temp.historia_de(v_paciente, v_ahora);
            INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva)
            VALUES (v_paciente, r.id_ocurrencia_turno, k, 'ATENDIDA', v_hora - INTERVAL '5 days') RETURNING id_reserva INTO v_reserva;
            INSERT INTO orden (id_paciente, id_funcionario, id_reserva, fecha_emision, orden_estado)
            VALUES (v_paciente, v_func, v_reserva, v_hora - INTERVAL '20 minutes', 'UTILIZADA') RETURNING numero_orden INTO v_orden;
            IF r.codigo_especialidad = 'CARD' THEN
                v_idx := (r.id_ocurrencia_turno + k)::int % 3 + 1;
                v_motivo := v_card[v_idx][1]; v_obs := v_card[v_idx][2]; v_ind := v_card[v_idx][3];
            ELSE
                v_idx := (r.id_ocurrencia_turno + k)::int % 5 + 1;
                v_motivo := v_clin[v_idx][1]; v_obs := v_clin[v_idx][2]; v_ind := v_clin[v_idx][3];
            END IF;
            INSERT INTO consulta (id_paciente, id_medico, id_historia_clinica, id_reserva, numero_orden, fecha, motivo, observaciones, indicaciones, fecha_registro)
            VALUES (v_paciente, r.id_medico, v_hist, v_reserva, v_orden, v_hora, v_motivo, v_obs, v_ind, v_hora + INTERVAL '15 minutes');
        END LOOP;
    END LOOP;

    -- ------------------------------------------------------------------ reservas de hoy y de las próximas dos semanas
    -- Hoy van los números 2 a 5 (el 1 es el del paciente de cada profesor, con la orden ya emitida): quedan reservas vigentes para que
    -- el funcionario emita la orden a cualquier hora entre las 7 y las 21. Las demás fechas, los números 1 y 2 (el 3 es de los pacientes).
    FOR r IN SELECT oc.id_ocurrencia_turno, oc.fecha
             FROM ocurrencia_turno oc JOIN turno_semanal t ON t.id_turno_semanal = oc.id_turno_semanal
             WHERE t.id_medico IN (v_m1, v_m2) AND t.codigo_especialidad IN ('CLIN', 'CARD') AND oc.fecha BETWEEN v_hoy AND v_hoy + 14
             ORDER BY oc.fecha, oc.id_ocurrencia_turno LOOP
        k_desde := CASE WHEN r.fecha = v_hoy THEN 2 ELSE 1 END;
        k_hasta := CASE WHEN r.fecha = v_hoy THEN 5 ELSE 2 END;
        FOR k IN k_desde..k_hasta LOOP
            v_paciente := v_pool[((r.id_ocurrencia_turno + k * 3) % v_n)::int + 1];
            INSERT INTO reserva (id_paciente, id_ocurrencia_turno, numero, reserva_estado, fecha_reserva)
            VALUES (v_paciente, r.id_ocurrencia_turno, k, 'VIGENTE', v_ahora - (k || ' days')::interval);
        END LOOP;
    END LOOP;
END
$$;
