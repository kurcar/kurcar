-- KURCAR: puesta a cero (temporada 2, 05-12-2026). BORRA todas las cartas, el progreso y las ofertas
-- del mercadillo de TODOS los jugadores. Las cuentas y los apodos se conservan.
-- Al volver a entrar, cada jugador empieza sin cartas y con un sobre de bienvenida.
delete from public.ofertas;
delete from public.cartas;
delete from public.progreso;
